//
//  FormStages.swift
//  Which part of a workout each stretch belongs to: warming up, the run
//  itself, easing off in the middle, cooling down, or stepped off the belt.
//
//  Form is only coached, averaged and pictured from the run. The treadmill's
//  own warm-up and cool-down stages count when it reports them, but a
//  cool-down done by hand never shows there, so belt speed and cadence decide
//  the rest. Heart rate isn't used: it lags the belt by a minute or more.
//

import Foundation

nonisolated enum FormStage: String, Codable, Sendable {
    case warmUp, run, easy, coolDown, offBelt
}

nonisolated enum FormStages {
    /// Below this many steps a minute, you're walking.
    static let runningSpm = 120.0
    /// Under this share of your usual pace isn't the run any more.
    static let paceShare = 0.75
    /// From this grade up, a walking cadence can still be hard work.
    static let climbPct = 5.0
    /// Under this share of the steps the stretch should hold, you were off the belt for part of it.
    static let stepShare = 0.75

    struct Moment: Sendable {
        var kph: Double?
        var gradePct: Double?
        var cadenceSpm: Double
        /// The treadmill's own stage, when it said.
        var session: String?
        /// Steps seen, as a share of those expected; nil when not known.
        var stepsSeen: Double?

        var isRunning: Bool { cadenceSpm >= FormStages.runningSpm || (gradePct ?? 0) >= FormStages.climbPct }
        /// Belt speed, with a climb counted as harder than the same speed on the flat.
        var effort: Double? { kph.map { $0 * (1 + max(0, gradePct ?? 0) / 20) } }
        var consoleStage: FormStage? {
            switch session?.lowercased() {
            case "warmup": .warmUp
            case "cooldown": .coolDown
            default: nil
            }
        }
        var steppedOff: Bool { (stepsSeen ?? 1) < FormStages.stepShare }
    }

    static func moment(_ r: FormReport) -> Moment {
        let expected = r.cadenceSpm / 60 * r.seconds
        return Moment(kph: r.beltKph, gradePct: r.gradePct, cadenceSpm: r.cadenceSpm, session: r.session,
                      stepsSeen: expected > 0 ? Double(r.steps) / expected : nil)
    }

    static func moment(_ s: FormSample) -> Moment {
        Moment(kph: s.beltKph, gradePct: s.gradePct, cadenceSpm: s.cadenceSpm)
    }

    /// The usual effort of the running part, or of all of it for a walk.
    static func usualEffort(_ moments: [Moment]) -> Double? {
        let running = moments.filter { $0.isRunning && $0.consoleStage == nil }
        return FormAnalysis.median((running.isEmpty ? moments : running).compactMap(\.effort))
    }

    /// Is this moment at the pace of the run, given the usual effort?
    static func atRunPace(_ m: Moment, usual: Double?) -> Bool {
        guard m.consoleStage == nil else { return false }
        guard let usual, let effort = m.effort else { return true }
        return effort >= usual * paceShare
    }

    /// Every stretch of a finished workout, looking back over all of it.
    static func classify(_ moments: [Moment]) -> [FormStage] {
        let usual = usualEffort(moments)
        // A walk has no running in it: then its own steady pace is the main part.
        let anyRunning = moments.contains { $0.isRunning && $0.consoleStage == nil }
        let main = moments.map { atRunPace($0, usual: usual) && ($0.isRunning || !anyRunning) }
        guard let first = main.firstIndex(of: true), let last = main.lastIndex(of: true) else {
            return moments.map { $0.consoleStage ?? .run }
        }
        return moments.indices.map { i in
            if i < first { return .warmUp }
            if i > last { return .coolDown }
            if moments[i].steppedOff { return .offBelt }
            return main[i] ? .run : .easy
        }
    }
}
