//
//  WalkStore.swift
//  The walks this phone has received, with how far each got toward Health.
//
//  Keeps the summary and a thinned-out profile for the charts. The full trace
//  goes into Health and is not kept here.
//

import Foundation
import Observation

enum SyncState: Codable, Equatable {
    case syncing
    case inHealth(UUID)
    /// Saved on this phone only: Health is off, or this is the demo treadmill.
    case onPhone
    case failed(String)
}

/// One point of a walk's chart, every `WalkRecord.pointEveryS` seconds.
struct WalkPoint: Codable, Equatable {
    let tS: Double
    let speedKph: Double
    let gradePct: Double
    let hrBpm: Int
}

struct WalkRecord: Codable, Identifiable, Equatable {
    var summary: WalkSummary
    var state: SyncState
    var points: [WalkPoint]
    /// Kcal written to Health, worked out from your weight.
    var kcal: Double?

    var id: UUID { summary.id }
    static let pointEveryS = 15.0

    static func points(from rows: [TraceRow]) -> [WalkPoint] {
        var out: [WalkPoint] = []
        var next = -Double.infinity
        for row in rows where row.tS >= next {
            out.append(WalkPoint(tS: row.tS, speedKph: row.speedKph, gradePct: row.gradePct, hrBpm: row.hrBpm))
            next = row.tS + pointEveryS
        }
        return out
    }
}

@Observable
final class WalkStore {
    private(set) var records: [WalkRecord] = []
    private let url: URL

    init(directory: URL = .applicationSupportDirectory) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appending(path: "walks.json")
        load()
    }

    func record(_ id: UUID) -> WalkRecord? { records.first { $0.id == id } }

    func upsert(_ record: WalkRecord) {
        if let i = records.firstIndex(where: { $0.id == record.id }) { records[i] = record } else { records.append(record) }
        records.sort { $0.summary.startedAtMs > $1.summary.startedAtMs }
        persist()
    }

    func setState(_ state: SyncState, for id: UUID) {
        guard let i = records.firstIndex(where: { $0.id == id }) else { return }
        records[i].state = state
        persist()
    }

    /// The demo treadmill's made-up walks, which must not sit among real ones.
    func removeDemoWalks() {
        guard records.contains(where: { $0.summary.personId == "demo" }) else { return }
        records.removeAll { $0.summary.personId == "demo" }
        persist()
    }

    func removeAll() {
        records = []
        persist()
    }

    /// Walks in the current week, Monday first.
    func thisWeek(now: Date = .now) -> [WalkRecord] {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        return records.filter { week.contains($0.summary.start) }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func load() {
        guard let data = try? Data(contentsOf: url) else { return }
        records = (try? JSONDecoder().decode([WalkRecord].self, from: data)) ?? []
    }
}
