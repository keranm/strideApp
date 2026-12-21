//
//  DemoConsole.swift
//  A treadmill that lives inside the app, so every screen can be tried with
//  no console on the network. It speaks the same ConsoleLink as the wifi one.
//
//  Its walks are made up, so the app never writes them to Apple Health on a
//  real phone (see AppModel.canWriteToHealth).
//

import Foundation

final class DemoConsole: ConsoleLink {
    var token: String?

    static let model = "Demo treadmill"
    private(set) var profile = ProfileUpdate()
    private(set) var routes: [RoutePayload] = []
    private var pending: [WalkDetail]
    private var confirmPolls = 0

    init(now: Date = .now) {
        pending = DemoConsole.makeWalks(now: now)
    }

    func info() async throws -> ConsoleInfo {
        ConsoleInfo(api: Contract.api, consoleId: PairedConsole.demoId, model: Self.model, app: "demo", pairing: true)
    }

    func requestPairing(phoneId: String, phoneName: String) async throws -> PairOffer {
        confirmPolls = 0
        return PairOffer(pairingId: "demo-pairing", personId: "demo", personName: "You",
                         code: String(format: "%06d", Int.random(in: 0...999_999)), expiresInS: 120)
    }

    /// Answers "waiting" once, as a real console does while someone walks over to tap Allow.
    func confirmPairing(_ pairingId: String) async throws -> PairStatus {
        confirmPolls += 1
        return confirmPolls < 2 ? .waiting : .paired(token: "demo-token")
    }

    func pendingWalks() async throws -> [WalkSummary] {
        try await Task.sleep(for: .milliseconds(400))
        return pending.map(\.summary)
    }

    func history() async throws -> [WalkSummary] { [] }

    /// The demo has no coach: the phone says the cue itself.
    func cue(line: String, detail: String) async throws -> CueReply { CueReply(accepted: false, voiced: false) }

    func live() async throws -> LiveState {
        LiveState(session: "running", moving: true, speedKph: 8.0, gradePct: 2)
    }

    func walk(_ id: UUID) async throws -> WalkDetail {
        try await Task.sleep(for: .milliseconds(250))
        guard let walk = pending.first(where: { $0.summary.id == id }) else {
            throw ConsoleError.server(status: 404, code: "no_such_walk")
        }
        return walk
    }

    func markSaved(_ id: UUID, healthId: UUID?) async throws {
        pending.removeAll { $0.summary.id == id }
    }

    func putProfile(_ profile: ProfileUpdate) async throws { self.profile = profile }
    func putRoutes(_ routes: [RoutePayload]) async throws { self.routes = routes }
    func unpair() async throws { token = nil }

    // MARK: - Made-up walks

    private struct Shape {
        let name: String
        let daysAgo: Int
        let startHour: Int
        /// (minutes, grade %, speed km/h)
        let blocks: [(Double, Double, Double)]
        let pauseAtMin: Double?
    }

    private static let shapes: [Shape] = [
        Shape(name: "Easy 30", daysAgo: 6, startHour: 7,
              blocks: [(5, 1, 4.6), (20, 2, 5.4), (5, 1, 4.6)], pauseAtMin: nil),
        Shape(name: "Valley route", daysAgo: 4, startHour: 18,
              blocks: [(4, 2, 5.0), (6, 6, 5.2), (5, 11, 4.6), (6, 4, 5.4), (8, 9, 4.8), (6, 2, 5.6), (5, 0, 4.8)], pauseAtMin: 17),
        Shape(name: "Intervals 6 × 2 min", daysAgo: 2, startHour: 6,
              blocks: [(5, 1, 5.0)] + Array(repeating: [(2.0, 1.0, 7.4), (2.0, 1.0, 4.8)], count: 6).flatMap { $0 } + [(5, 0, 4.6)],
              pauseAtMin: nil),
        Shape(name: "Hospital hill", daysAgo: 0, startHour: 6,
              blocks: [(4, 2, 5.0), (8, 4.5, 5.4), (8, 9.5, 4.9), (5, 5, 5.6), (8, 9.5, 4.9), (5, 3, 5.8), (4, 1, 5.0)], pauseAtMin: nil),
    ]

    static func makeWalks(now: Date) -> [WalkDetail] {
        let calendar = Calendar.current
        var rng = SystemRandomNumberGenerator()
        return shapes.compactMap { shape in
            guard let day = calendar.date(byAdding: .day, value: -shape.daysAgo, to: now),
                  var start = calendar.date(bySettingHour: shape.startHour, minute: 42, second: 0, of: day) else { return nil }
            if start > now { start = now.addingTimeInterval(-3 * 3600) }
            return walk(shape, start: start, rng: &rng)
        }
    }

    private static func walk(_ shape: Shape, start: Date, rng: inout SystemRandomNumberGenerator) -> WalkDetail {
        var rows: [[Double]] = []
        var events: [WalkEvent] = []
        var t = 0.0, active = 0.0, distance = 0.0, climb = 0.0, hr = 96.0
        var hrSum = 0.0, hrMax = 0.0
        var minute = 0.0
        for (i, block) in shape.blocks.enumerated() {
            events.append(WalkEvent(tS: t, type: .segment, label: i == 0 ? "Warm up" : (i == shape.blocks.count - 1 ? "Cool down" : "Block \(i)")))
            for _ in 0..<Int(block.0 * 60) {
                if let pause = shape.pauseAtMin, minute < pause, minute + 1.0 / 60 >= pause {
                    events.append(WalkEvent(tS: t, type: .pause, label: nil))
                    t += 45
                    events.append(WalkEvent(tS: t, type: .resume, label: nil))
                }
                let speed = block.2 + Double.random(in: -0.05...0.05, using: &rng)
                let step = speed / 3.6
                distance += step
                climb += step * max(block.1, 0) / 100
                let target = 92 + block.1 * 4.2 + (speed - 4.5) * 9
                hr += (target - hr) * 0.02 + Double.random(in: -0.6...0.6, using: &rng)
                hrSum += hr; hrMax = max(hrMax, hr)
                rows.append([t, (distance * 10).rounded() / 10, (speed * 10).rounded() / 10, block.1, hr.rounded()])
                t += 1; active += 1; minute += 1.0 / 60
            }
        }
        let day = start.formatted(.iso8601.year().month().day())
        let summary = WalkSummary(
            id: stableId("\(shape.name)|\(day)"), personId: "demo",
            startedAtMs: Int64(start.timeIntervalSince1970 * 1000),
            endedAtMs: Int64(start.addingTimeInterval(t).timeIntervalSince1970 * 1000),
            activeS: active, distanceM: distance.rounded(), climbM: climb.rounded(),
            boardKcal: (active / 60 * 6).rounded(),
            avgHr: Int((hrSum / active).rounded()), maxHr: Int(hrMax.rounded()),
            plan: shape.name, machine: model)
        return WalkDetail(summary: summary, events: events,
                          trace: Trace(columns: ["tS", "distanceM", "speedKph", "gradePct", "hrBpm"], rows: rows))
    }

    /// The same walk gets the same id on every launch, so the app recognises
    /// one it already has instead of saving it again.
    private static func stableId(_ key: String) -> UUID {
        func fnv(_ seed: UInt64) -> UInt64 {
            var h = seed
            for b in key.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
            return h
        }
        let a = fnv(0xcbf29ce484222325), b = fnv(0x84222325cbf29ce4)
        var bytes = [UInt8](repeating: 0, count: 16)
        for i in 0..<8 { bytes[i] = UInt8(truncatingIfNeeded: a >> (8 * i)); bytes[8 + i] = UInt8(truncatingIfNeeded: b >> (8 * i)) }
        bytes[6] = (bytes[6] & 0x0F) | 0x40   // version 4 layout
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
