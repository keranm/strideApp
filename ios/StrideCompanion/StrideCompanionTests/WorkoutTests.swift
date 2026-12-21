import Foundation
import Testing
@testable import Stride_Companion

struct EnergyTests {
    @Test func `walking at 5 km/h on the flat matches the ACSM equation`() {
        // S = 83.33 m/min; net VO2 = 0.1 * 83.33 = 8.33 ml/kg/min.
        let vo2 = Energy.netVO2(speedKph: 5, gradePct: 0)
        #expect(abs(vo2 - 8.333) < 0.01)
        // 80 kg for an hour: 8.333 * 80 / 1000 * 5 * 60 = 200 kcal.
        let hour = Energy.kcalPerSecond(speedKph: 5, gradePct: 0, weightKg: 80) * 3600
        #expect(abs(hour - 200) < 1)
    }

    @Test func `a 10% climb costs about three times the flat at walking pace`() {
        let flat = Energy.netVO2(speedKph: 5, gradePct: 0)
        let climb = Energy.netVO2(speedKph: 5, gradePct: 10)
        #expect(abs(climb / flat - 2.8) < 0.01)
    }

    @Test func `declines count as flat, and standing still costs nothing`() {
        #expect(Energy.netVO2(speedKph: 5, gradePct: -3) == Energy.netVO2(speedKph: 5, gradePct: 0))
        #expect(Energy.netVO2(speedKph: 0, gradePct: 8) == 0)
    }

    @Test(arguments: [6.5, 7.0, 7.5])
    func `between walking and running the cost blends`(kph: Double) {
        let s = kph * 1000 / 60
        let v = Energy.netVO2(speedKph: kph, gradePct: 0)
        #expect(v > 0.1 * s && v < 0.2 * s)
    }
}

struct WorkoutPlanTests {
    /// 60 s walking, a 30 s pause, 25 s walking, at 5 km/h with a strap.
    static func walk(heartRate: Int = 120, kph: Double = 5) -> WalkDetail {
        var rows: [[Double]] = []
        var d = 0.0
        for t in 0..<60 { d += kph / 3.6; rows.append([Double(t), d, kph, 4, Double(heartRate)]) }
        for t in 90..<115 { d += kph / 3.6; rows.append([Double(t), d, kph, 0, Double(heartRate)]) }
        let start: Int64 = 1_766_300_000_000
        let summary = WalkSummary(id: UUID(), personId: "p1", startedAtMs: start, endedAtMs: start + 115_000,
                                  activeS: 85, distanceM: d, climbM: 3, boardKcal: 10,
                                  avgHr: heartRate, maxHr: heartRate, plan: "Test hill", machine: "Test")
        return WalkDetail(summary: summary,
                          events: [WalkEvent(tS: 0, type: .segment, label: "Climb"),
                                   WalkEvent(tS: 60, type: .pause, label: nil),
                                   WalkEvent(tS: 90, type: .resume, label: nil),
                                   WalkEvent(tS: 90, type: .segment, label: "Flat")],
                          trace: Trace(columns: ["tS", "distanceM", "speedKph", "gradePct", "hrBpm"], rows: rows))
    }

    @Test func `distance chunks add up to the belt distance and never span the pause`() throws {
        let walk = Self.walk()
        let plan = try WorkoutPlan.make(from: walk, weightKg: 80)
        #expect(abs(plan.totalDistanceM - walk.summary.distanceM) < 0.5)
        let pauseStart = walk.summary.start.addingTimeInterval(60)
        let pauseEnd = walk.summary.start.addingTimeInterval(90)
        for chunk in plan.distance {
            #expect(chunk.end <= pauseStart || chunk.start >= pauseEnd)
            #expect(chunk.end.timeIntervalSince(chunk.start) <= WorkoutPlan.chunkS + 1)
        }
    }

    @Test func `energy follows weight when Health has it`() throws {
        let light = try WorkoutPlan.make(from: Self.walk(), weightKg: 60)
        let heavy = try WorkoutPlan.make(from: Self.walk(), weightKg: 90)
        #expect(abs(heavy.totalKcal / light.totalKcal - 1.5) < 0.001)
        #expect(light.energySource == .weight(60))
    }

    @Test func `without a weight the board's total is spread over the walk`() throws {
        let plan = try WorkoutPlan.make(from: Self.walk(), weightKg: nil)
        #expect(plan.energySource == .boardTotal)
        #expect(abs(plan.totalKcal - 10) < 0.001)
    }

    @Test func `pauses, resumes and segments become events`() throws {
        let plan = try WorkoutPlan.make(from: Self.walk(), weightKg: 80)
        let start = Self.walk().summary.start
        #expect(plan.events.contains(.pause(start.addingTimeInterval(60))))
        #expect(plan.events.contains(.resume(start.addingTimeInterval(90))))
        let segments = plan.events.compactMap { if case let .segment(i, label) = $0 { (i, label) } else { nil } }
        #expect(segments.map(\.1) == ["Climb", "Flat"])
        #expect(segments[0].0.end == start.addingTimeInterval(90))
    }

    @Test func `heart rate is thinned to one reading every five seconds, and absent without a strap`() throws {
        let plan = try WorkoutPlan.make(from: Self.walk(), weightKg: 80)
        #expect(plan.heartRate.count == 12 + 5)
        let noStrap = try WorkoutPlan.make(from: Self.walk(heartRate: 0), weightKg: 80)
        #expect(noStrap.heartRate.isEmpty)
    }

    @Test func `walking or running is decided by average belt speed`() throws {
        #expect(try WorkoutPlan.make(from: Self.walk(kph: 5), weightKg: 80).activity == .walking)
        #expect(try WorkoutPlan.make(from: Self.walk(kph: 9), weightKg: 80).activity == .running)
    }
}

@MainActor
struct DemoConsoleTests {
    @Test func `pairing waits once for Allow, then hands over a token`() async throws {
        let demo = DemoConsole()
        let offer = try await demo.requestPairing(phoneId: "x", phoneName: "Test")
        #expect(offer.code.count == 6)
        #expect(try await demo.confirmPairing(offer.pairingId) == .waiting)
        #expect(try await demo.confirmPairing(offer.pairingId) == .paired(token: "demo-token"))
    }

    @Test func `demo walks keep their ids across launches, and leave once saved`() async throws {
        let now = Date(timeIntervalSince1970: 1_766_300_000)
        let first = DemoConsole(now: now), second = DemoConsole(now: now)
        let a = try await first.pendingWalks(), b = try await second.pendingWalks()
        #expect(a.map(\.id) == b.map(\.id))
        #expect(a.count == 4)
        try await first.markSaved(a[0].id, healthId: nil)
        #expect(try await first.pendingWalks().count == 3)
    }

    @Test func `every demo walk turns into a workout`() async throws {
        let demo = DemoConsole()
        for summary in try await demo.pendingWalks() {
            let plan = try WorkoutPlan.make(from: try await demo.walk(summary.id), weightKg: 75)
            #expect(abs(plan.totalDistanceM - summary.distanceM) < 1)
            #expect(plan.totalKcal > 0)
        }
    }
}

struct SummaryOnlyTests {
    static let summary = WalkSummary(id: UUID(), personId: "p1", startedAtMs: 1_766_300_000_000,
                                     endedAtMs: 1_766_300_000_000 + 1_800_000, activeS: 1800,
                                     distanceM: 2500, climbM: 50, boardKcal: 180, avgHr: 0, maxHr: 0,
                                     plan: "", machine: "Test")

    @Test func `an old walk becomes one distance and one energy sample, nothing more`() {
        let plan = WorkoutPlan.summaryOnly(Self.summary, weightKg: 80)
        #expect(plan.distance.count == 1 && plan.totalDistanceM == 2500)
        #expect(plan.energy.count == 1 && plan.totalKcal > 0)
        #expect(plan.heartRate.isEmpty && plan.events.isEmpty)
        #expect(plan.end.timeIntervalSince(plan.start) == 1800)
    }

    @Test func `without a weight it uses the board's calories`() {
        let plan = WorkoutPlan.summaryOnly(Self.summary, weightKg: nil)
        #expect(plan.totalKcal == 180)
        #expect(plan.energySource == .boardTotal)
    }
}
