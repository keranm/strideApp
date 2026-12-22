//
//  FormCoach.swift
//  Coaching through a run. The camera measures every fifteen seconds; this
//  decides when one of those measurements is worth a word.
//
//  One thing at a time, cadence and gaze first, as the Antigravity report
//  advises. A cue only once a habit has shown up in two stretches running,
//  at most one every three minutes, and the same thing not twice inside five.
//  Cadence is aimed 5% above what you do once settled at this pace, not
//  straight at 160: that is the step the report says to take first. When a cue
//  has worked, it says so. Only the run is coached: nothing is said while you
//  warm up, ease off, cool down or step off the belt (see FormStages).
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

    /// Stretches at a new pace before cadence is measured: it takes a minute to settle.
    static let settle = 2
    /// A change of belt speed this big is a new pace, with its own cadence to start from.
    static let newPaceKph = 0.75

    /// Where you are in the workout, as far as can be told so far.
    private(set) var stage = FormStage.warmUp
    private(set) var startCadence: Double?
    private var moments: [FormStages.Moment] = []
    private var paceKph: Double?
    private var atPace = 0
    private var paceCadences: [Double] = []
    private var off: [String: Int] = [:]
    private var good: [String: Int] = [:]
    private var lastCueAt: Double?
    private var lastFor: [String: Double] = [:]
    /// Things it has mentioned and is waiting to see better.
    private var waiting: Set<String> = []
    private var previousGrade: Double?
    private var hillAhead = false
    private var latest: FormReport?

    /// The cadence to aim for now: 5% up on what you do at this pace, never
    /// past 158. Nil until you've settled into the run.
    var cadenceAim: Double? { startCadence.map { min(158, ($0 * 1.05).rounded()) } }

    /// Order matters: the first one that needs saying is the one said.
    static let priority = ["cadence", "head", "shin", "bounce", "trunk", "knee"]

    mutating func observe(_ r: FormReport) {
        let moment = FormStages.moment(r)
        moments.append(moment)
        stage = stageNow(moment)
        guard stage == .run else {
            // Nothing seen here counts towards a cue, and nothing is said.
            latest = nil
            off = [:]
            good = [:]
            hillAhead = false
            previousGrade = nil
            return
        }

        if let kph = r.beltKph, paceKph.map({ abs(kph - $0) >= Self.newPaceKph }) ?? true {
            paceKph = kph
            atPace = 0
            paceCadences = []
            startCadence = nil
            off["cadence"] = 0
            good["cadence"] = 0
        }
        atPace += 1
        if atPace > Self.settle, paceCadences.count < 3 {
            paceCadences.append(r.cadenceSpm)
            if paceCadences.count >= 2 { startCadence = FormAnalysis.median(paceCadences) }
        }

        for m in FormTargets.metrics(for: r) {
            let isOff: Bool, isGood: Bool
            if m.id == "cadence" {
                isOff = cadenceAim.map { r.cadenceSpm < $0 - 2 } ?? false
                isGood = cadenceAim.map { r.cadenceSpm >= $0 - 1 } ?? false
            } else {
                isOff = m.verdict == .work
                isGood = m.verdict == .good
            }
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

    /// Without the rest of the workout to look at, dropping well under your
    /// usual pace is easing off. If you pick it up again, coaching does too.
    private func stageNow(_ m: FormStages.Moment) -> FormStage {
        if let console = m.consoleStage { return console }
        if m.steppedOff { return .offBelt }
        if m.isRunning, FormStages.atRunPace(m, usual: FormStages.usualEffort(moments)) { return .run }
        return paceKph == nil && latest == nil && atPace == 0 ? .warmUp : .easy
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
                       clickSpm: max(cadenceAim ?? 0, (r.cadenceSpm * 1.05).rounded()))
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
            "A lot of up and down. Quicker, lighter steps, and keep your head level."
        case "trunk":
            r.trunkLeanDeg < (FormTargets.metrics(for: r).first { $0.id == "trunk" }?.target.lowerBound ?? 5)
                ? "Tip forward slightly from your ankles, body straight, no bend at the waist."
                : "You're folding forward. Stand tall, hips under your shoulders."
        case "knee":
            r.kneeBendDeg < 16 ? "Firm landings. Bring each foot down closer under you, knee soft, and land quietly."
                               : "Sinking into each landing. Stay a little taller through the leg."
        default: nil
        }
    }

    private func praise(_ id: String, _ r: FormReport) -> String? {
        switch id {
        case "cadence": "That's it. \(Int(r.cadenceSpm.rounded())) steps a minute. Hold that rhythm."
        case "head": "Better. Eyes on your spot, keep them there."
        case "shin": "Good. Your foot's landing under you now."
        case "bounce": "Smoother. Less up and down."
        case "trunk": "Good lean."
        case "knee": "Good, softer landings."
        default: nil
        }
    }

    private func describe(_ r: FormReport) -> String {
        String(format: "cadence %.0f (aim %@), shin %+.0f°, head %+.0f°, trunk %+.0f°, bounce %.0f cm",
               r.cadenceSpm, cadenceAim.map { "\(Int($0))" } ?? "not set", r.shinDeg, r.headDeg, r.trunkLeanDeg, r.bounceCm)
    }
}

nonisolated enum FormRun {
    /// One report for a whole run: the median of every stretch of the run
    /// itself, all the stretches for the charts, the cues, and the pictures.
    /// Warm-up and cool-down are kept in the timeline but not in the numbers.
    static func combine(_ windows: [(atS: Double, report: FormReport)], cues: [FormCue],
                        snapshots: [FormSnapshot], startedAt: Date) -> FormReport? {
        guard let first = windows.first?.report else { return nil }
        let stages = FormStages.classify(windows.map { FormStages.moment($0.report) })
        var run = zip(windows, stages).filter { $0.1 == .run }.map(\.0.report)
        if run.isEmpty { run = windows.map(\.report) }
        func med(_ k: KeyPath<FormReport, Double>) -> Double { FormAnalysis.median(run.map { $0[keyPath: k] }) ?? 0 }
        var r = first
        r.id = UUID()
        r.recordedAt = startedAt
        r.session = nil
        r.seconds = (windows.last?.atS ?? 0) + (windows.last?.report.seconds ?? 0)
        r.runSeconds = run.reduce(0) { $0 + $1.seconds }
        r.steps = run.reduce(0) { $0 + $1.steps }
        r.cadenceSpm = med(\.cadenceSpm)
        r.shinDeg = med(\.shinDeg)
        r.footAheadCm = med(\.footAheadCm)
        r.footAheadPctLeg = med(\.footAheadPctLeg)
        r.kneeBendDeg = med(\.kneeBendDeg)
        r.trunkLeanDeg = med(\.trunkLeanDeg)
        r.headDeg = med(\.headDeg)
        r.bounceCm = med(\.bounceCm)
        r.elbowDeg = FormAnalysis.median(run.compactMap(\.elbowDeg))
        r.beltKph = mean(run.compactMap(\.beltKph))
        r.gradePct = mean(run.compactMap(\.gradePct))
        r.timeline = zip(windows, stages).map { w, stage in
            FormSample(atS: w.atS, cadenceSpm: w.report.cadenceSpm, shinDeg: w.report.shinDeg,
                       kneeBendDeg: w.report.kneeBendDeg, trunkLeanDeg: w.report.trunkLeanDeg,
                       headDeg: w.report.headDeg, bounceCm: w.report.bounceCm,
                       beltKph: w.report.beltKph, gradePct: w.report.gradePct, stage: stage)
        }
        r.cues = cues
        r.snapshots = snapshots
        return r
    }

    /// Which of the stretches with pictures to show: one early in the run and
    /// one late. Indexes into `windows`; never the warm-up or cool-down.
    static func pictured(_ windows: [FormReport], withStills: [Int]) -> (early: Int?, late: Int?) {
        let stages = FormStages.classify(windows.map(FormStages.moment))
        let usable = withStills.filter { windows.indices.contains($0) && stages[$0] == .run }
        guard let early = usable.first else { return (nil, nil) }
        return (early, usable.count > 1 ? usable.last : nil)
    }

    /// A run kept before stages were worked out: the same numbers again, from
    /// the run alone. Its pictures were taken in the warm-up and cool-down.
    static func restaged(_ report: FormReport) -> FormReport {
        guard let timeline = report.timeline, timeline.count > 1, timeline.allSatisfy({ $0.stage == nil }) else { return report }
        let stages = FormStages.classify(timeline.map(FormStages.moment))
        var r = report
        r.timeline = zip(timeline, stages).map { s, stage in var s = s; s.stage = stage; return s }
        let run = zip(timeline, stages).filter { $0.1 == .run }.map(\.0)
        guard !run.isEmpty else { return r }
        func med(_ k: KeyPath<FormSample, Double>) -> Double { FormAnalysis.median(run.map { $0[keyPath: k] }) ?? 0 }
        r.cadenceSpm = med(\.cadenceSpm)
        r.shinDeg = med(\.shinDeg)
        r.kneeBendDeg = med(\.kneeBendDeg)
        r.trunkLeanDeg = med(\.trunkLeanDeg)
        r.headDeg = med(\.headDeg)
        r.bounceCm = med(\.bounceCm)
        r.beltKph = mean(run.compactMap(\.beltKph))
        r.gradePct = mean(run.compactMap(\.gradePct))
        return r
    }

    private static func mean(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }
}
