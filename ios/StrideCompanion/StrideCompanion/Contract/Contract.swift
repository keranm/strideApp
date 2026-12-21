//
//  Contract.swift
//  The messages STRIDE and the phone exchange. See CONTRACT.md.
//
//  Plain values, nonisolated, so they decode anywhere and cross any actor.
//

import Foundation

nonisolated enum Contract {
    static let api = 1
    static let serviceType = "_stride._tcp"
}

// MARK: - Info and pairing

nonisolated struct ConsoleInfo: Codable, Sendable, Equatable {
    let api: Int
    let consoleId: String
    let model: String
    let app: String
    let pairing: Bool
}

/// What the belt is doing right now (`GET /v1/live`).
nonisolated struct LiveState: Codable, Sendable, Equatable {
    let session: String
    let moving: Bool
    let speedKph: Double
    let gradePct: Double
}

/// A form cue for the console's coach (`POST /v1/cue`).
nonisolated struct CueRequest: Codable, Sendable {
    let line: String
    let detail: String
}

/// Whether the coach took the cue, and whether it will say it aloud.
nonisolated struct CueReply: Codable, Sendable, Equatable {
    let accepted: Bool
    let voiced: Bool
    /// When not accepted: "busy" means try again later; anything else means
    /// the console won't say it, so the phone should.
    var reason: String? = nil

    var tryLater: Bool { !accepted && reason == "busy" }
}

nonisolated struct PairRequest: Codable, Sendable {
    let phoneId: String
    let phoneName: String
}

nonisolated struct PairOffer: Codable, Sendable, Equatable {
    let pairingId: String
    /// Absent when the person is chosen on the treadmill, at Allow.
    let personId: String?
    let personName: String?
    let code: String
    let expiresInS: Int
}

nonisolated enum PairStatus: Sendable, Equatable {
    case waiting
    /// The person comes with the token when it was chosen on the treadmill.
    case paired(token: String, personId: String? = nil, personName: String? = nil)
}

nonisolated struct PairStatusBody: Codable, Sendable {
    let status: String
    let token: String?
    var personId: String? = nil
    var personName: String? = nil

    func decoded() throws -> PairStatus {
        switch status {
        case "waiting": return .waiting
        case "paired":
            guard let token, !token.isEmpty else { throw ConsoleError.malformed("paired without a token") }
            return .paired(token: token, personId: personId, personName: personName)
        default: throw ConsoleError.malformed("unknown pairing status \(status)")
        }
    }
}

// MARK: - Walks

nonisolated struct WalkSummary: Codable, Sendable, Equatable, Identifiable {
    let id: UUID
    let personId: String
    let startedAtMs: Int64
    let endedAtMs: Int64
    let activeS: Double
    let distanceM: Double
    let climbM: Double
    let boardKcal: Double
    let avgHr: Int
    let maxHr: Int
    let plan: String
    let machine: String

    var start: Date { Date(timeIntervalSince1970: Double(startedAtMs) / 1000) }
    var end: Date { Date(timeIntervalSince1970: Double(endedAtMs) / 1000) }
    var hasHeartRate: Bool { avgHr > 0 }
    /// Belt distance over active time, in km/h.
    var averageKph: Double { activeS > 0 ? distanceM / activeS * 3.6 : 0 }
    /// What the console calls a walk with no plan: it may well have been a run.
    var title: String { plan.isEmpty ? "Manual workout" : plan }
}

nonisolated struct WalkList: Codable, Sendable {
    let walks: [WalkSummary]
}

nonisolated struct WalkEvent: Codable, Sendable, Equatable {
    enum Kind: String, Codable, Sendable { case pause, resume, segment }
    let tS: Double
    let type: Kind
    let label: String?
}

/// One second of a walk, decoded from the trace's named columns.
nonisolated struct TraceRow: Sendable, Equatable {
    let tS: Double
    let distanceM: Double
    let speedKph: Double
    let gradePct: Double
    /// 0 when no heart rate source was connected.
    let hrBpm: Int
}

nonisolated struct Trace: Codable, Sendable, Equatable {
    let columns: [String]
    let rows: [[Double]]

    /// Rows by column name, so the console can add columns without breaking us.
    func decodedRows() throws -> [TraceRow] {
        func index(_ name: String) throws -> Int {
            guard let i = columns.firstIndex(of: name) else { throw ConsoleError.malformed("trace has no \(name) column") }
            return i
        }
        let t = try index("tS"), d = try index("distanceM"), v = try index("speedKph"), g = try index("gradePct")
        let hr = columns.firstIndex(of: "hrBpm")
        let width = [t, d, v, g, hr ?? 0].max()! + 1
        return try rows.map { row in
            guard row.count >= width else { throw ConsoleError.malformed("short trace row") }
            return TraceRow(tS: row[t], distanceM: row[d], speedKph: row[v], gradePct: row[g],
                            hrBpm: hr.map { Int(row[$0].rounded()) } ?? 0)
        }
    }
}

nonisolated struct WalkDetail: Codable, Sendable, Equatable {
    let summary: WalkSummary
    let events: [WalkEvent]
    let trace: Trace
}

nonisolated struct SavedBody: Codable, Sendable {
    let healthId: String?
}

// MARK: - Phone to console

nonisolated struct ProfileUpdate: Codable, Sendable, Equatable {
    var weightKg: Double?
    var age: Int?
    var restingHr: Int?
    var maxHr: Int?

    // Encode nulls explicitly: a null means "Health doesn't know, keep yours".
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(weightKg, forKey: .weightKg)
        try c.encode(age, forKey: .age)
        try c.encode(restingHr, forKey: .restingHr)
        try c.encode(maxHr, forKey: .maxHr)
    }
}

/// One route, in the console's existing `routes.json` format.
nonisolated struct RoutePayload: Codable, Sendable, Equatable {
    let id: String
    let name: String
    let distance_m: Int
    let climb_m: Int
    let segments: [[Double]]
}

nonisolated struct RoutesBody: Codable, Sendable {
    let routes: [RoutePayload]
}

nonisolated struct ErrorBody: Codable, Sendable {
    let error: String
    let message: String?
}

// MARK: - Errors

nonisolated enum ConsoleError: Error, Equatable, LocalizedError {
    case unreachable
    case notPairing
    case refused
    case expired
    case unauthorised
    case server(status: Int, code: String)
    /// A refusal the console put into words.
    case said(String)
    case malformed(String)

    var errorDescription: String? {
        switch self {
        case .unreachable: "Can't reach the treadmill. Check it's on and on the same Wi‑Fi."
        case .notPairing: "The treadmill isn't taking new phones right now."
        case .refused: "Pairing was cancelled on the treadmill."
        case .expired: "The pairing code expired. Start again on the treadmill."
        case .unauthorised: "This phone was unpaired on the treadmill."
        case .server(let status, let code): "The treadmill answered \(status) (\(code))."
        case .said(let message): message
        case .malformed(let what): "The treadmill sent something unexpected: \(what)."
        }
    }
}
