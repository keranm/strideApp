//
//  FormCoach.swift
//  Coaching through a run. The camera measures every fifteen seconds; this
//  decides when one of those measurements is worth a word.
//
//  One thing at a time, cadence and gaze first, as the Antigravity report
//  advises. A cue only once a habit has shown up in two stretches running,
//  at most one every three minutes, and the same thing not twice inside five.
//  Cadence is aimed 5% above where you started, not straight at 160: that is
//  the step the report says to take first. When a cue has worked, it says so.
//

import Foundation

nonisolated struct FormCoach: Sendable {
    struct Cue: Equatable, Sendable {
        let metric: String
        let line: String
        let detail: String
        /// Steps a minute for the phone to click at afterwards, so the beat is heard, not guessed.
        var clickSpm: Double? = nil
    }

    static let gapS = 180.0
    static let sameMetricGapS = 300.0
    /// Stretches in a row a habit must show before it's mentioned.
    static let streak = 2

    private(set) var startCadence: Double?
    private var openingCadences: [Double] = []
    private var off: [String: Int] = [:]
    private var good: [String: Int] = [:]
    private var lastCueAt: Double?
    private var lastFor: [String: Double] = [:]
    /// Things it has mentioned and is waiting to see better.
    private var waiting: Set<String> = []
    private var previousGrade: Double?
    private var hillAhead = false
    private var latest: FormReport?

    /// The cadence to aim for now: 5% up on where you started, never past 160.
    var cadenceAim: Double {
        guard let startCadence else { return 158 }
        return min(158, (startCadence * 1.05).rounded())
    }

    /// Order matters: the first one that needs saying is the one said.
    static let priority = ["cadence", "head", "shin", "bounce", "trunk", "knee"]

    mutating func observe(_ r: FormReport) {
        if openingCadences.count < 3 {
            openingCadences.append(r.cadenceSpm)
            if openingCadences.count >= 2 { startCadence = FormAnalysis.median(openingCadences) }
        }
        for m in FormTargets.metrics(for: r) {
            let isOff = m.id == "cadence" ? r.cadenceSpm < cadenceAim - 2 : m.verdict == .work
            let isGood = m.id == "cadence" ? r.cadenceSpm >= cadenceAim - 1 : m.verdict == .good
            off[m.id] = isOff ? (off[m.id] ?? 0) + 1 : 0
            good[m.id] = isGood ? (good[m.id] ?? 0) + 1 : 0
        }
        if let grade = r.gradePct {
            if let previousGrade, grade - previousGrade >= 3, grade >= 5 { hillAhead = true }
            if grade < 5 { hillAhead = false }
            previousGrade = grade
        }
        latest = r
    }

    /// What to say now, if anything. Nothing changes until `delivered`, so a
    /// cue the treadmill couldn't take yet is offered again next time.
    func next(at t: Double) -> Cue? {
        guard let r = latest else { return nil }
        if let lastCueAt, t - lastCueAt < Self.gapS { return nil }
        func free(_ id: String) -> Bool { lastFor[id].map { t - $0 >= Self.sameMetricGapS } ?? true }

        if hillAhead, free("hill") {
            return Cue(metric: "hill", line: "Hill. Shorten your steps and keep the beat quick, like a lower gear. Lean in from the ankles.",
                       detail: String(format: "grade %.1f%%, cadence %.0f", r.gradePct ?? 0, r.cadenceSpm),
                       clickSpm: max(cadenceAim, (r.cadenceSpm * 1.05).rounded()))
        }
        // Praise first: hearing that a change worked is what makes it stick.
        for id in Self.priority where waiting.contains(id) && (good[id] ?? 0) >= Self.streak {
            if let line = praise(id, r) { return Cue(metric: "\(id)_good", line: line, detail: describe(r)) }
        }
        for id in Self.priority where (off[id] ?? 0) >= Self.streak && free(id) {
            if let line = cue(id, r) {
                return Cue(metric: id, line: line, detail: describe(r), clickSpm: id == "cadence" ? cadenceAim : nil)
            }
        }
        return nil
    }

    mutating func delivered(_ cue: Cue, at t: Double) {
        lastCueAt = t
        lastFor[cue.metric] = t
        if cue.metric == "hill" { hillAhead = false; return }
        if cue.metric.hasSuffix("_good") {
            let id = String(cue.metric.dropLast(5))
            waiting.remove(id)
            lastFor[id] = t
        } else {
            waiting.insert(cue.metric)
        }
    }

    // MARK: Lines, short enough to hear over a belt

    private func cue(_ id: String, _ r: FormReport) -> String? {
        switch id {
        case "cadence":
            "You're at \(Int(r.cadenceSpm.rounded())) steps a minute. Same speed, shorter steps, more of them. Put a foot down on every click."
        case "head":
            "Head's dropping. Find your spot on the wall at eye height and keep your eyes on it. Chin back, not down."
        case "shin":
            "Your foot's landing out in front. Shorten the step and let it drop under your knee. Listen for a soft pat, not a thud."
        case "bounce":
            "You're bouncing. Keep your head level, as if under a low ceiling, and push the belt back, not up."
        case "trunk":
            r.trunkLeanDeg < (FormTargets.metrics(for: r).first { $0.id == "trunk" }?.target.lowerBound ?? 5)
                ? "Tip forward slightly from your ankles, body straight, no bend at the waist."
                : "You're folding forward. Stand tall, hips under your shoulders."
        case "knee":
            r.kneeBendDeg < 16 ? "Landing on a straight leg. Let the knee give a little as each foot touches, like a small hop."
                               : "Sinking into each landing. Stay a little taller through the leg."
        default: nil
        }
    }

    private func praise(_ id: String, _ r: FormReport) -> String? {
        switch id {
        case "cadence": "That's it. \(Int(r.cadenceSpm.rounded())) steps a minute. Hold that rhythm."
        case "head": "Better. Eyes on your spot, keep them there."
        case "shin": "Good. Your foot's landing under you now."
        case "bounce": "Smoother. Less bounce."
        case "trunk": "Good lean."
        case "knee": "Good, softer landings."
        default: nil
        }
    }

    private func describe(_ r: FormReport) -> String {
        String(format: "cadence %.0f (aim %.0f), shin %+.0f°, head %+.0f°, trunk %+.0f°, bounce %.0f cm",
               r.cadenceSpm, cadenceAim, r.shinDeg, r.headDeg, r.trunkLeanDeg, r.bounceCm)
    }
}

nonisolated enum FormRun {
    /// One report for a whole run: the median of every stretch, the stretches
    /// themselves for the charts, the cues, and stills from the start and end.
    static func combine(_ windows: [(atS: Double, report: FormReport)], cues: [FormCue],
                        snapshots: [FormSnapshot], startedAt: Date) -> FormReport? {
        guard let first = windows.first?.report else { return nil }
        func med(_ k: KeyPath<FormReport, Double>) -> Double { FormAnalysis.median(windows.map { $0.report[keyPath: k] }) ?? 0 }
        var r = first
        r.id = UUID()
        r.recordedAt = startedAt
        r.seconds = (windows.last?.atS ?? 0) + (windows.last?.report.seconds ?? 0)
        r.steps = windows.reduce(0) { $0 + $1.report.steps }
        r.cadenceSpm = med(\.cadenceSpm)
        r.shinDeg = med(\.shinDeg)
        r.footAheadCm = med(\.footAheadCm)
        r.footAheadPctLeg = med(\.footAheadPctLeg)
        r.kneeBendDeg = med(\.kneeBendDeg)
        r.trunkLeanDeg = med(\.trunkLeanDeg)
        r.headDeg = med(\.headDeg)
        r.bounceCm = med(\.bounceCm)
        r.elbowDeg = FormAnalysis.median(windows.compactMap(\.report.elbowDeg))
        let speeds = windows.compactMap(\.report.beltKph), grades = windows.compactMap(\.report.gradePct)
        r.beltKph = speeds.isEmpty ? nil : speeds.reduce(0, +) / Double(speeds.count)
        r.gradePct = grades.isEmpty ? nil : grades.reduce(0, +) / Double(grades.count)
        r.timeline = windows.map { w in
            FormSample(atS: w.atS, cadenceSpm: w.report.cadenceSpm, shinDeg: w.report.shinDeg,
                       kneeBendDeg: w.report.kneeBendDeg, trunkLeanDeg: w.report.trunkLeanDeg,
                       headDeg: w.report.headDeg, bounceCm: w.report.bounceCm,
                       beltKph: w.report.beltKph, gradePct: w.report.gradePct)
        }
        r.cues = cues
        r.snapshots = snapshots
        return r
    }
}
