//
//  RouteLibrary.swift
//  The routes you chose to walk on the treadmill.
//
//  Stores the converted incline profile, never the GPS track: no file on this
//  phone could put you anywhere. Carried over from AH for HA's RouteStore.
//

import Foundation
import Observation

struct SavedRoute: Codable, Identifiable, Equatable {
    /// The originating workout's id, so adding the same walk twice replaces it.
    let id: UUID
    var name: String
    let recordedAt: Date
    let distanceM: Double
    let segments: [RouteSegment]
    /// The compressed grade at each grid point, so difficulty can re-run the
    /// quantiser rather than scaling finished segments (see AH for HA's notes:
    /// scaling segments broke the one-step comfort rule on the belt).
    var grades: [Double] = []
    var difficulty: Double = 1.0

    var walkedSegments: [RouteSegment] {
        guard difficulty != 1.0, !grades.isEmpty else { return segments }
        return RouteConverter.plan(grades.map { RouteConverter.compress($0 * difficulty) },
                                   spacing: RouteConverter.gridM)
    }

    var climbM: Double { RouteConverter.climb(of: walkedSegments) }
    var maxGrade: Double { walkedSegments.map(\.incline).max() ?? 0 }

    var payload: RoutePayload {
        RoutePayload(id: id.uuidString, name: name,
                     distance_m: Int(distanceM.rounded()), climb_m: Int(climbM.rounded()),
                     segments: walkedSegments.map(\.triple))
    }

    static func defaultName(recordedAt: Date, distanceM: Double) -> String {
        String(format: "%@ %.1f km", recordedAt.formatted(.dateTime.weekday(.wide)), distanceM / 1000)
    }
}

@Observable
final class RouteLibrary {
    private(set) var routes: [SavedRoute] = []
    /// What the console last accepted, so the app knows when to send again.
    private(set) var sentFingerprint: String?

    private let url: URL
    private static let sentKey = "RouteLibrary.sent"

    init(directory: URL = .applicationSupportDirectory) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appending(path: "routes.json")
        sentFingerprint = UserDefaults.standard.string(forKey: Self.sentKey)
        load()
    }

    var needsSending: Bool { fingerprint != sentFingerprint }

    private var fingerprint: String {
        routes.map { "\($0.id):\($0.name):\($0.difficulty):\($0.segments.count)" }.joined(separator: "|")
    }

    func contains(_ id: UUID) -> Bool { routes.contains { $0.id == id } }

    func save(_ route: SavedRoute) {
        if let i = routes.firstIndex(where: { $0.id == route.id }) { routes[i] = route } else { routes.append(route) }
        routes.sort { $0.recordedAt > $1.recordedAt }
        persist()
    }

    func remove(_ id: UUID) {
        routes.removeAll { $0.id == id }
        persist()
    }

    func markSent() {
        sentFingerprint = fingerprint
        UserDefaults.standard.set(fingerprint, forKey: Self.sentKey)
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(routes) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func load() {
        guard let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        routes = (try? decoder.decode([SavedRoute].self, from: data)) ?? []
    }
}
