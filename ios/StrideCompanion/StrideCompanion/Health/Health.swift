//
//  Health.swift
//  Everything the app reads from and writes to Apple Health.
//

import Foundation
import HealthKit
import os

final class Health {
    let store = HKHealthStore()
    private let log = Logger(subsystem: "dev.stride.companion", category: "health")

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private let shareTypes: Set<HKSampleType> = [
        .workoutType(),
        HKQuantityType(.distanceWalkingRunning),
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.heartRate),
    ]

    private let readTypes: Set<HKObjectType> = [
        .workoutType(),
        HKSeriesType.workoutRoute(),
        HKQuantityType(.bodyMass),
        HKQuantityType(.height),
        HKQuantityType(.restingHeartRate),
        HKQuantityType(.heartRate),
        HKQuantityType(.distanceWalkingRunning),
        HKCharacteristicType(.dateOfBirth),
    ]

    /// Shows Apple's sheet the first time; after that it returns at once.
    func requestAccess() async throws {
        try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
    }

    /// Whether workouts can be written. (Read access is never revealed by iOS.)
    var canWriteWorkouts: Bool {
        store.authorizationStatus(for: .workoutType()) == .sharingAuthorized
    }

    // MARK: - Writing a walk

    /// The workout already saved for this walk, if any. Keeps a walk from being
    /// written twice when the console's "saved" confirmation didn't arrive.
    func existingWorkout(for walkId: UUID) async throws -> HKWorkout? {
        let predicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID,
                                                    allowedValues: [walkId.uuidString])
        let query = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [], limit: 1)
        return try await query.result(for: store).first
    }

    /// Whether another app or a Watch already recorded heart rate during this
    /// time. If so, the strap's readings would only duplicate it.
    private func othersRecordedHeartRate(during interval: DateInterval) async throws -> Bool {
        let when = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end, options: .strictStartDate)
        let notMine = NSCompoundPredicate(notPredicateWithSubpredicate: HKQuery.predicateForObjects(from: .default()))
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRate),
                                         predicate: NSCompoundPredicate(andPredicateWithSubpredicates: [when, notMine]))],
            sortDescriptors: [], limit: 1)
        return try await !query.result(for: store).isEmpty
    }

    /// Whether any workout, from any app or watch, overlaps this time. Used so an
    /// imported old walk never doubles one already in Health.
    func anyWorkout(overlapping interval: DateInterval) async throws -> Bool {
        let when = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end, options: [])
        let query = HKSampleQueryDescriptor(predicates: [.workout(when)], sortDescriptors: [], limit: 1)
        return try await !query.result(for: store).isEmpty
    }

    /// Saves the walk as one workout and returns its id.
    func save(_ plan: WorkoutPlan) async throws -> UUID {
        if let existing = try await existingWorkout(for: plan.walkId) {
            log.info("walk already in Health as \(existing.uuid, privacy: .public)")
            return existing.uuid
        }

        let configuration = HKWorkoutConfiguration()
        configuration.activityType = plan.activity == .running ? .running : .walking
        configuration.locationType = .indoor
        let device = HKDevice(name: plan.machine, manufacturer: nil, model: plan.machine,
                              hardwareVersion: nil, firmwareVersion: nil, softwareVersion: "STRIDE",
                              localIdentifier: nil, udiDeviceIdentifier: nil)
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: device)

        try await builder.beginCollection(at: plan.start)

        var samples: [HKSample] = []
        let distanceType = HKQuantityType(.distanceWalkingRunning)
        samples += plan.distance.map {
            HKQuantitySample(type: distanceType, quantity: HKQuantity(unit: .meter(), doubleValue: $0.value),
                             start: $0.start, end: $0.end, device: device, metadata: nil)
        }
        let energyType = HKQuantityType(.activeEnergyBurned)
        samples += plan.energy.map {
            HKQuantitySample(type: energyType, quantity: HKQuantity(unit: .kilocalorie(), doubleValue: $0.value),
                             start: $0.start, end: $0.end, device: device, metadata: nil)
        }
        if !plan.heartRate.isEmpty,
           try await !othersRecordedHeartRate(during: DateInterval(start: plan.start, end: plan.end)) {
            let hrType = HKQuantityType(.heartRate)
            let bpm = HKUnit.count().unitDivided(by: .minute())
            samples += plan.heartRate.map {
                HKQuantitySample(type: hrType, quantity: HKQuantity(unit: bpm, doubleValue: Double($0.bpm)),
                                 start: $0.at, end: $0.at, device: device, metadata: nil)
            }
        }
        if !samples.isEmpty { try await builder.addSamples(samples) }

        let events: [HKWorkoutEvent] = plan.events.map {
            switch $0 {
            case .pause(let at):
                HKWorkoutEvent(type: .pause, dateInterval: DateInterval(start: at, duration: 0), metadata: nil)
            case .resume(let at):
                HKWorkoutEvent(type: .resume, dateInterval: DateInterval(start: at, duration: 0), metadata: nil)
            case .segment(let interval, let label):
                HKWorkoutEvent(type: .segment, dateInterval: interval, metadata: ["StrideSegment": label])
            }
        }
        if !events.isEmpty { try await builder.addWorkoutEvents(events) }

        var metadata: [String: Any] = [
            HKMetadataKeyIndoorWorkout: true,
            HKMetadataKeyExternalUUID: plan.walkId.uuidString,
            "StrideMachine": plan.machine,
        ]
        if plan.climbM > 0 {
            metadata[HKMetadataKeyElevationAscended] = HKQuantity(unit: .meter(), doubleValue: plan.climbM)
        }
        if !plan.plan.isEmpty { metadata["StridePlan"] = plan.plan }
        try await builder.addMetadata(metadata)

        try await builder.endCollection(at: plan.end)
        guard let workout = try await builder.finishWorkout() else {
            throw HealthError.notSaved
        }
        log.info("saved walk \(plan.walkId, privacy: .public) as \(workout.uuid, privacy: .public)")
        return workout.uuid
    }

    // MARK: - Reading the profile

    struct Profile: Equatable {
        var weightKg: Double?
        var age: Int?
        var restingHr: Int?
        /// For scaling form measurements to centimetres. Stays on the phone.
        var heightCm: Double?

        var asUpdate: ProfileUpdate { ProfileUpdate(weightKg: weightKg, age: age, restingHr: restingHr, maxHr: nil) }
        var isEmpty: Bool { weightKg == nil && age == nil && restingHr == nil }
    }

    func profile() async -> Profile {
        var profile = Profile()
        profile.weightKg = await latest(.bodyMass, unit: .gramUnit(with: .kilo)).map { ($0 * 10).rounded() / 10 }
        profile.heightCm = await latest(.height, unit: .meterUnit(with: .centi))
        profile.restingHr = await latest(.restingHeartRate, unit: .count().unitDivided(by: .minute())).map { Int($0.rounded()) }
        if let birth = try? store.dateOfBirthComponents(), let date = Calendar.current.date(from: birth) {
            profile.age = Calendar.current.dateComponents([.year], from: date, to: .now).year
        }
        return profile
    }

    private func latest(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(id))],
                                            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        return try? await query.result(for: store).first?.quantity.doubleValue(for: unit)
    }

    // MARK: - Outdoor walks, for routes

    struct OutdoorWalk: Identifiable, Equatable {
        let id: UUID
        let start: Date
        let distanceM: Double
        let ascentM: Double?
    }

    /// Outdoor walks, runs and hikes from the last few months, newest first.
    /// Whether one has a route is only known when it's converted.
    func outdoorWalks(days: Int = 120) async -> [OutdoorWalk] {
        let since = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        let kinds = NSCompoundPredicate(orPredicateWithSubpredicates: [
            HKQuery.predicateForWorkouts(with: .walking),
            HKQuery.predicateForWorkouts(with: .running),
            HKQuery.predicateForWorkouts(with: .hiking),
        ])
        let recent = HKQuery.predicateForSamples(withStart: since, end: nil)
        let query = HKSampleQueryDescriptor(
            predicates: [.workout(NSCompoundPredicate(andPredicateWithSubpredicates: [kinds, recent]))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)], limit: 200)
        guard let workouts = try? await query.result(for: store) else { return [] }
        return workouts.compactMap { w in
            if (w.metadata?[HKMetadataKeyIndoorWorkout] as? Bool) == true { return nil }
            let distance = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meter()) ?? 0
            guard distance >= 500 else { return nil }
            let ascent = (w.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter())
            return OutdoorWalk(id: w.uuid, start: w.startDate, distanceM: distance, ascentM: ascent)
        }
    }
}

enum HealthError: Error, LocalizedError {
    case notSaved
    var errorDescription: String? { "Apple Health didn't keep the workout." }
}
