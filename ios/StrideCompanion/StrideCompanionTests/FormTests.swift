import CoreGraphics
import Foundation
import Testing
@testable import Stride_Companion

/// A stick runner with known numbers, facing +x, filmed at 60 frames a second.
struct FormAnalysisTests {
    static func runner(spm: Double, trunkDeg: Double = 6, headDeg: Double = 40, bouncePx: Double = 20,
                       facing: Double = 1, seconds: Double = 10) -> [PoseFrame] {
        let thigh = 200.0, shin = 200.0
        let legHz = spm / 120                      // one leg's cycle is two steps
        var frames: [PoseFrame] = []
        for i in 0..<Int(seconds * 60) {
            let t = Double(i) / 60
            let hip = CGPoint(x: 500, y: 600 + bouncePx / 2 * cos(2 * .pi * 2 * legHz * t))
            let trunk = trunkDeg * .pi / 180
            let torso = 300.0
            let shoulder = CGPoint(x: hip.x + facing * torso * sin(trunk), y: hip.y - torso * cos(trunk))
            let neck = trunk + headDeg * .pi / 180
            let ear = CGPoint(x: shoulder.x + facing * 80 * sin(neck), y: shoulder.y - 80 * cos(neck))
            let nose = CGPoint(x: ear.x + facing * 30, y: ear.y + 5)
            var points: [Joint: CGPoint] = [.leftShoulder: shoulder, .rightShoulder: shoulder,
                                           .leftHip: hip, .rightHip: hip, .leftEar: ear, .nose: nose]
            for (side, phase) in [(FormAnalysis.Side.left, 0.0), (.right, Double.pi)] {
                // Ankle swings 150 px either side of the hip, lifting during the swing back.
                let s = sin(2 * .pi * legHz * t + phase)
                let ankle = CGPoint(x: hip.x + facing * 150 * s,
                                    y: hip.y + 380 - max(0, 60 * cos(2 * .pi * legHz * t + phase)))
                // Knee by the two-bone solution, bending forward.
                let dx = Double(ankle.x - hip.x), dy = Double(ankle.y - hip.y)
                let d = min(hypot(dx, dy), thigh + shin - 0.001)
                let a = acos((thigh * thigh + d * d - shin * shin) / (2 * thigh * d))
                let base = atan2(dy, dx)
                let bend = base - facing * a
                let knee = CGPoint(x: hip.x + thigh * cos(bend), y: hip.y + thigh * sin(bend))
                points[side.ankle] = ankle
                points[side.knee] = knee
            }
            frames.append(PoseFrame(t: t, points: points))
        }
        return frames
    }

    @Test(arguments: [140.0, 150.0, 165.0])
    func `cadence comes back within two steps a minute`(spm: Double) throws {
        let r = try FormAnalysis.analyse(Self.runner(spm: spm), heightCm: 175)
        #expect(abs(r.cadenceSpm - spm) < 2, "measured \(r.cadenceSpm)")
    }

    @Test func `trunk and head angles come back, whichever way the runner faces`() throws {
        for facing in [1.0, -1.0] {
            let r = try FormAnalysis.analyse(Self.runner(spm: 150, trunkDeg: 8, headDeg: 45, facing: facing), heightCm: 175)
            #expect(abs(r.trunkLeanDeg - 8) < 0.5)
            #expect(abs(r.headDeg - 45) < 0.5)
            #expect(abs(r.cadenceSpm - 150) < 2)
        }
    }

    @Test func `bounce is scaled to centimetres from height`() throws {
        // 20 px of bounce on a 400 px leg; a 175 cm person's leg is 0.49 × 175 cm.
        let r = try FormAnalysis.analyse(Self.runner(spm: 150, bouncePx: 20), heightCm: 175)
        #expect(abs(r.bounceCm - 20 * 0.49 * 175 / 400) < 0.6, "measured \(r.bounceCm)")
    }

    @Test func `a clip with nobody in it says so`() {
        #expect(throws: FormAnalysis.Problem.self) { try FormAnalysis.analyse([], heightCm: nil) }
    }

    @Test func `the thing to work on is the biggest miss`() throws {
        var r = try FormAnalysis.analyse(Self.runner(spm: 140, headDeg: 50), heightCm: 175)
        r.gradePct = 2
        // Cadence 140 against 158–168 is under two band-widths out; head 50 against −5–15 is 1.75.
        let focus = try #require(FormTargets.focus(for: r))
        #expect(["cadence", "head"].contains(focus.id))
    }
}

struct FormCoachTests {
    static func window(spm: Double, head: Double = 10, shin: Double = 3, grade: Double = 2, kph: Double? = 8,
                       bounce: Double = 7, session: String? = "running", seenShare: Double = 1) -> FormReport {
        var r = FormReport(seconds: 15, steps: Int((spm / 4 * seenShare).rounded()), cadenceSpm: spm, shinDeg: shin,
                           footAheadCm: 10, footAheadPctLeg: 12,
                           kneeBendDeg: 18, trunkLeanDeg: 7, headDeg: head, bounceCm: bounce, elbowDeg: 90,
                           heightCm: 175, heightFromHealth: true, beltKph: kph, gradePct: grade)
        r.session = session
        return r
    }

    /// A coach that has seen `n` stretches at one cadence.
    static func settled(spm: Double, n: Int = 5, head: Double = 10) -> FormCoach {
        var coach = FormCoach()
        for _ in 0..<n { coach.observe(window(spm: spm, head: head)) }
        return coach
    }

    /// The shape of a real run: the belt's warm-up, two paces, then a cool-down by hand.
    static let run: [FormReport] =
        [(3.0, 90.0, "warmup", 2), (6, 98, "warmup", 2), (7, 122, "warmup", 4),
         (8, 141, "running", 20), (10, 147, "running", 40), (8, 141, "running", 5),
         (7, 134, "running", 6), (6, 95, "running", 6), (5, 89, "running", 4)]
        .flatMap { kph, spm, session, n in
            (0..<n).map { _ in window(spm: spm, head: spm < 120 ? 30 : 10, grade: 0, kph: kph, session: session) }
        }

    @Test func `cadence is aimed five percent above your settled pace`() {
        #expect(Self.settled(spm: 140, n: 3).cadenceAim == nil)
        #expect(Self.settled(spm: 140, n: 4).cadenceAim == 147)
    }

    @Test func `walking in the warm-up never sets the aim`() throws {
        var coach = FormCoach()
        for r in Self.run.prefix(8) { coach.observe(r) }
        #expect(coach.stage == .warmUp)
        #expect(coach.cadenceAim == nil)
        for r in Self.run[8..<20] { coach.observe(r) }
        #expect(coach.stage == .run)
        #expect(coach.cadenceAim == 148)
    }

    @Test func `a faster pace gets its own aim`() {
        var coach = Self.settled(spm: 140)
        for _ in 0..<5 { coach.observe(Self.window(spm: 147, kph: 10)) }
        #expect(coach.cadenceAim == 154)
    }

    @Test func `nothing is said in the warm-up or the cool-down`() {
        var coach = FormCoach()
        var saidAt: [Int] = []
        for (i, r) in Self.run.enumerated() {
            coach.observe(r)
            let t = Double(i + 1) * 15
            if let cue = coach.next(at: t) { coach.delivered(cue, at: t); saidAt.append(i) }
        }
        #expect(!saidAt.isEmpty)
        #expect(saidAt.allSatisfy { (8..<73).contains($0) }, "spoke at \(saidAt)")
        #expect(coach.stage == .easy)
    }

    @Test func `stepping off for a moment is not a habit`() {
        var coach = Self.settled(spm: 160)
        for _ in 0..<2 { coach.observe(Self.window(spm: 160, head: 50, seenShare: 0.4)) }
        #expect(coach.stage == .offBelt)
        #expect(coach.next(at: 300) == nil)
    }

    @Test func `a habit has to show twice before it is mentioned, with a click to follow`() throws {
        var coach = Self.settled(spm: 140, n: 4)
        #expect(coach.next(at: 60) == nil)
        coach.observe(Self.window(spm: 140))
        let cue = try #require(coach.next(at: 75))
        #expect(cue.metric == "cadence")
        #expect(cue.clickSpm == 147)
    }

    @Test func `a cue the treadmill couldn't take is offered again, a delivered one is not`() throws {
        var coach = Self.settled(spm: 140)
        let cue = try #require(coach.next(at: 45))
        #expect(coach.next(at: 60) == cue)            // not delivered: still waiting to be said
        coach.delivered(cue, at: 60)
        coach.observe(Self.window(spm: 140))
        #expect(coach.next(at: 120) == nil)           // inside the three-minute gap
    }

    @Test func `when a cue works, it says so`() throws {
        var coach = Self.settled(spm: 140)
        coach.delivered(try #require(coach.next(at: 45)), at: 45)
        coach.observe(Self.window(spm: 149))
        coach.observe(Self.window(spm: 150))
        let praise = try #require(coach.next(at: 240))
        #expect(praise.metric == "cadence_good")
        #expect(praise.line.contains("150"))
    }

    @Test func `head is next once cadence is fine`() throws {
        #expect(try #require(Self.settled(spm: 160, head: 50).next(at: 30)).metric == "head")
    }

    @Test func `a climb gets the lower-gear cue`() throws {
        var coach = FormCoach()
        coach.observe(Self.window(spm: 160, grade: 2))
        coach.observe(Self.window(spm: 160, grade: 9.5))
        #expect(try #require(coach.next(at: 30)).metric == "hill")
    }

    @Test func `a run is summed up by the median of its stretches`() throws {
        let windows = [140.0, 150, 160].enumerated().map { (Double($0.offset) * 15, Self.window(spm: $0.element)) }
        let run = try #require(FormRun.combine(windows, cues: [], snapshots: [], startedAt: .now))
        #expect(run.cadenceSpm == 150)
        #expect(run.timeline?.count == 3)
        #expect(run.isRun)
        #expect(run.seconds == 45)
    }

    @Test func `the warm-up and cool-down are kept but not counted`() throws {
        let windows = Self.run.enumerated().map { (Double($0.offset) * 15, $0.element) }
        let run = try #require(FormRun.combine(windows, cues: [], snapshots: [], startedAt: .now))
        let stages = try #require(run.timeline).map(\.stage)
        #expect(stages.prefix(8).allSatisfy { $0 == .warmUp })
        #expect(stages[8..<73].allSatisfy { $0 == .run })
        #expect(stages[73...].allSatisfy { $0 == .coolDown })
        #expect(run.cadenceSpm == 147)
        #expect(run.headDeg == 10)
        #expect(run.runSeconds == 975.0)
    }

    @Test func `pictures come from the run, early and late`() {
        let stills = Array(stride(from: 0, to: Self.run.count, by: 4))
        let pick = FormRun.pictured(Self.run, withStills: stills)
        #expect(pick.early == 8)
        #expect(pick.late == 72)
        #expect(FormRun.pictured(Self.run, withStills: [0, 80]).early == nil)
    }

    @Test func `an older run is worked out again from its running part`() throws {
        let windows = Self.run.enumerated().map { (Double($0.offset) * 15, $0.element) }
        var old = try #require(FormRun.combine(windows, cues: [], snapshots: [], startedAt: .now))
        old.timeline = old.timeline?.map { var s = $0; s.stage = nil; return s }
        old.cadenceSpm = 120
        let new = FormRun.restaged(old)
        #expect(new.cadenceSpm == 147)
        #expect(new.timeline?.first?.stage == .warmUp)
    }

    @Test func `a walk with no running in it still has a main part`() {
        let walk = [3.0, 5, 5, 5, 5, 3].map { FormStages.moment(Self.window(spm: 100, grade: 0, kph: $0)) }
        #expect(FormStages.classify(walk) == [.warmUp, .run, .run, .run, .run, .coolDown])
    }

    @Test func `a run is never compared with a walking look`() {
        var run = Self.window(spm: 145), walk = Self.window(spm: 95, kph: 2), earlier = Self.window(spm: 140)
        run.recordedAt = .now
        walk.recordedAt = .now.addingTimeInterval(-60)
        earlier.recordedAt = .now.addingTimeInterval(-120)
        #expect(FormStore.comparable(to: run, in: [run, walk, earlier])?.id == earlier.id)
    }

    @Test func `every thing it can tell you to work on has a how-to`() {
        for id in FormCoach.priority { #expect(FormGuide.for(id) != nil, "\(id)") }
    }
}

struct FormSnapshotTests {
    @Test func `a look picks a landing and a posture moment`() throws {
        let frames = FormAnalysisTests.runner(spm: 150).map { PoseFrame(t: $0.t, points: $0.points, size: CGSize(width: 720, height: 1280)) }
        let r = try FormAnalysis.analyse(frames, heightCm: 175)
        let kinds = (r.snapshots ?? []).map(\.kind)
        #expect(kinds == [.landing, .posture])
        #expect(r.snapshots?.first?.width == 720)
    }

    @Test func `two pictures of the same kind keep their own files`() throws {
        let frames = FormAnalysisTests.runner(spm: 150)
        var r = try FormAnalysis.analyse(frames, heightCm: 175)
        let one = try #require(r.snapshots?.first)
        var two = one
        two.t = one.t + 100
        r.snapshots = [one, two]
        let kept = FormStore.keep([one.t: Data([1]), two.t: Data([2])], for: r)
        let files = try #require(kept.snapshots).compactMap(\.file)
        #expect(Set(files).count == 2)
        #expect(try Data(contentsOf: FormStore.still(files[0])) == Data([1]))
        for f in files { try? FileManager.default.removeItem(at: FormStore.still(f)) }
    }

    @Test func `the numbers under a picture are that picture's`() throws {
        let r = try FormAnalysis.analyse(FormAnalysisTests.runner(spm: 150, trunkDeg: 8, headDeg: 30), heightCm: 175)
        let posture = try #require(r.snapshots?.last)
        #expect(abs(try #require(posture.trunkLeanDeg) - 8) < 0.5)
        #expect(abs(try #require(posture.headDeg) - 30) < 0.5)
        let landing = try #require(r.snapshots?.first)
        #expect(abs(try #require(landing.shinDeg) - r.shinDeg) < 3)
    }
}
