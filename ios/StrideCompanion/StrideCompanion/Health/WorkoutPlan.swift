//
//  WorkoutPlan.swift
//  A walk from the console, turned into what Health stores: one workout with
//  distance, energy and heart-rate samples, and its pauses and segments.
//
//  No HealthKit here, so every decision in it can be tested on a Mac.
//

import Foundation

nonisolated struct WorkoutPlan: Sendable, Equatable {
    enum Activity: Sendable, Equatable { case walking, running }

    struct Chunk: Sendable, Equatable {
        let start: Date
        let end: Date
        let value: Double
    }

    struct Beat: Sendable, Equatable {
        let at: Date
        let bpm: Int
    }

    enum Event: Sendable, Equatable {
        case pause(Date)
        case resume(Date)
        case segment(DateInterval, label: String)
    }

    enum EnergySource: Sendable, Equatable {
        /// Worked out from the person's weight. The normal case.
        case weight(Double)
        /// No weight in Health: the board's total, spread over the walk in
        /// proportion to the effort of each moment.
        case boardTotal
    }

    let walkId: UUID
    let activity: Activity
    let start: Date
    let end: Date
    let distance: [Chunk]
    let energy: [Chunk]
    let heartRate: [Beat]
    let events: [Event]
    let climbM: Double
    let plan: String
    let machine: String
    let energySource: EnergySource

    var totalDistanceM: Double { distance.reduce(0) { $0 + $1.value } }
    var totalKcal: Double { energy.reduce(0) { $0 + $1.value } }

    /// Seconds per distance and energy sample. Health charts these, and the
    /// rings count them; ten seconds keeps an hour to 360 of each.
    static let chunkS = 10.0
    /// A gap longer than this in the trace is a pause, not a missed row.
    static let gapS = 2.5
    /// Average belt speed at or above this makes it a run.
    static let runningFromKph = 7.5
    static let heartRateEveryS = 5.0

    static func make(from walk: WalkDetail, weightKg: Double?) throws -> WorkoutPlan {
        let rows = try walk.trace.decodedRows().sorted { $0.tS < $1.tS }
        let summary = walk.summary
        let start = summary.start
        func at(_ t: Double) -> Date { start.addingTimeInterval(t) }

        // Effort per row, in kcal at 1 kg: the shape of the energy curve.
        let unit = rows.map { Energy.kcalPerSecond(speedKph: $0.speedKph, gradePct: $0.gradePct, weightKg: 1) }
        let source: EnergySource
        let perKg: Double
        if let weightKg, weightKg > 20 {
            source = .weight(weightKg)
            perKg = weightKg
        } else {
            source = .boardTotal
            let shape = unit.reduce(0, +)
            perKg = shape > 0 ? summary.boardKcal / shape : 0
        }

        // Chunks of up to chunkS seconds, broken at pauses.
        var distance: [Chunk] = [], energy: [Chunk] = []
        var i = 0
        // Belt distance is cumulative from the start, so the first row's distance counts too.
        var lastDistance = 0.0
        while i < rows.count {
            let first = i
            var j = i
            var kcal = 0.0
            while j < rows.count {
                if j > first, rows[j].tS - rows[j - 1].tS > gapS { break }
                if rows[j].tS - rows[first].tS >= chunkS { break }
                kcal += unit[j] * perKg
                j += 1
            }
            let last = j - 1
            let chunkStart = at(rows[first].tS)
            let chunkEnd = at(rows[last].tS + 1)
            let d = max(rows[last].distanceM - lastDistance, 0)
            lastDistance = rows[last].distanceM
            if d > 0 { distance.append(Chunk(start: chunkStart, end: chunkEnd, value: d)) }
            if kcal > 0 { energy.append(Chunk(start: chunkStart, end: chunkEnd, value: kcal)) }
            i = j
        }

        // Heart rate every few seconds, where there was any.
        var beats: [Beat] = []
        var nextBeat = -Double.infinity
        for row in rows where row.hrBpm > 0 && row.tS >= nextBeat {
            beats.append(Beat(at: at(row.tS), bpm: row.hrBpm))
            nextBeat = row.tS + heartRateEveryS
        }

        // Events. Segments run until the next segment, or the end.
        let endT = max((rows.last?.tS ?? 0) + 1, summary.activeS)
        let end = max(summary.end, at(endT))
        var events: [Event] = []
        let segments = walk.events.filter { $0.type == .segment }.sorted { $0.tS < $1.tS }
        for (k, seg) in segments.enumerated() {
            let segEnd = k + 1 < segments.count ? at(segments[k + 1].tS) : end
            let segStart = at(seg.tS)
            if segEnd > segStart {
                events.append(.segment(DateInterval(start: segStart, end: segEnd), label: seg.label ?? "Segment \(k + 1)"))
            }
        }
        for e in walk.events.sorted(by: { $0.tS < $1.tS }) {
            switch e.type {
            case .pause: events.append(.pause(at(e.tS)))
            case .resume: events.append(.resume(at(e.tS)))
            case .segment: break
            }
        }

        return WorkoutPlan(
            walkId: summary.id,
            activity: summary.averageKph >= runningFromKph ? .running : .walking,
            start: start, end: end,
            distance: distance, energy: energy, heartRate: beats, events: events,
            climbM: summary.climbM, plan: summary.plan, machine: summary.machine,
            energySource: source)
    }

    /// A walk the console only kept a summary of (from before the phone link):
    /// one distance sample and one energy sample across the whole walk, no
    /// heart rate, no events. Less detail, nothing invented.
    static func summaryOnly(_ summary: WalkSummary, weightKg: Double?) -> WorkoutPlan {
        let start = summary.start
        let end = max(summary.end, start.addingTimeInterval(max(summary.activeS, 1)))
        let kcal: Double
        let source: EnergySource
        if let weightKg, weightKg > 20, summary.activeS > 0 {
            // The average pace up the average grade, for the time on the belt.
            let grade = summary.distanceM > 0 ? summary.climbM / summary.distanceM * 100 : 0
            kcal = Energy.kcalPerSecond(speedKph: summary.averageKph, gradePct: grade, weightKg: weightKg) * summary.activeS
            source = .weight(weightKg)
        } else {
            kcal = summary.boardKcal
            source = .boardTotal
        }
        return WorkoutPlan(
            walkId: summary.id,
            activity: summary.averageKph >= runningFromKph ? .running : .walking,
            start: start, end: end,
            distance: summary.distanceM > 0 ? [Chunk(start: start, end: end, value: summary.distanceM)] : [],
            energy: kcal > 0 ? [Chunk(start: start, end: end, value: kcal)] : [],
            heartRate: [], events: [],
            climbM: summary.climbM, plan: summary.plan, machine: summary.machine,
            energySource: source)
    }
}
