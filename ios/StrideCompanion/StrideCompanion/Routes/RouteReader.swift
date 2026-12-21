//
//  RouteReader.swift
//  The HealthKit half of route import: a workout's recorded route in, a deck
//  profile out.
//
//  Ported from AH for HA's reader to HealthKit's async query descriptors,
//  which Swift 6 accepts without callback plumbing. All the correctness lives
//  in RouteConverter, which is unchanged and checked by tools/route_check.swift.
//

import Foundation
import HealthKit
import CoreLocation

final class RouteReader {
    private let store: HKHealthStore

    init(store: HKHealthStore) { self.store = store }

    /// `nil` when the workout has no route, or too little survived cleaning.
    func profile(forWorkoutId id: UUID) async -> RouteProfile? {
        guard let workout = await workout(id) else { return nil }
        let fixes = await fixes(for: workout)
        guard !fixes.isEmpty else { return nil }
        let ascent = (workout.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter())
        return RouteConverter.convert(fixes, barometricClimbM: ascent)
    }

    private func workout(_ id: UUID) async -> HKWorkout? {
        let query = HKSampleQueryDescriptor(predicates: [.workout(HKQuery.predicateForObject(with: id))],
                                            sortDescriptors: [], limit: 1)
        return try? await query.result(for: store).first
    }

    private func fixes(for workout: HKWorkout) async -> [RouteFix] {
        let query = HKSampleQueryDescriptor(
            predicates: [.sample(type: HKSeriesType.workoutRoute(), predicate: HKQuery.predicateForObjects(from: workout))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        guard let routes = try? await query.result(for: store) else { return [] }
        var out: [RouteFix] = []
        for case let route as HKWorkoutRoute in routes {
            do {
                for try await location in HKWorkoutRouteQueryDescriptor(route).results(for: store) {
                    out.append(RouteFix(lat: location.coordinate.latitude, lon: location.coordinate.longitude,
                                        altitude: location.altitude,
                                        horizontalAccuracy: location.horizontalAccuracy,
                                        verticalAccuracy: location.verticalAccuracy,
                                        timestamp: location.timestamp))
                }
            } catch {
                continue
            }
        }
        return out
    }
}
