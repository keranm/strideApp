//
//  ConsoleLink.swift
//  Everything the app asks of a treadmill. One wifi implementation, one demo.
//

import Foundation

protocol ConsoleLink: AnyObject {
    /// Set once paired; sent with every request that needs it.
    var token: String? { get set }

    func info() async throws -> ConsoleInfo
    func requestPairing(phoneId: String, phoneName: String) async throws -> PairOffer
    func confirmPairing(_ pairingId: String) async throws -> PairStatus
    func pendingWalks() async throws -> [WalkSummary]
    /// Walks from before the phone link: summaries only, never "pending".
    func history() async throws -> [WalkSummary]
    func live() async throws -> LiveState
    func cue(line: String, detail: String) async throws -> CueReply
    func walk(_ id: UUID) async throws -> WalkDetail
    func markSaved(_ id: UUID, healthId: UUID?) async throws
    func putProfile(_ profile: ProfileUpdate) async throws
    func putRoutes(_ routes: [RoutePayload]) async throws
    func unpair() async throws
}

/// What the phone remembers about the treadmill it's paired with.
/// The token itself lives in the Keychain, not here.
struct PairedConsole: Codable, Equatable {
    let consoleId: String
    let model: String
    let personId: String
    let personName: String
    /// The Bonjour service name, to find it again on the network.
    let serviceName: String
    /// The last address it answered on, used if Bonjour is slow.
    var lastURL: URL?
    let isDemo: Bool

    private static let key = "PairedConsole"
    static let demoId = "demo"

    static func load() -> PairedConsole? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(PairedConsole.self, from: data)
    }

    func store() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }

    static func forget() {
        UserDefaults.standard.removeObject(forKey: key)
        Keychain.delete()
    }
}
