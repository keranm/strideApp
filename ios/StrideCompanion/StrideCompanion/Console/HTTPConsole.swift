//
//  HTTPConsole.swift
//  The wifi link: JSON over HTTP to the console's local service.
//

import Foundation
import os

final class HTTPConsole: ConsoleLink {
    let baseURL: URL
    var token: String?

    private let session: URLSession
    private let log = Logger(subsystem: "dev.stride.companion", category: "http")

    init(baseURL: URL, token: String? = nil) {
        self.baseURL = baseURL
        self.token = token
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
    }

    func info() async throws -> ConsoleInfo {
        try await send("GET", "v1/info", authorised: false)
    }

    func requestPairing(phoneId: String, phoneName: String) async throws -> PairOffer {
        try await send("POST", "v1/pair", body: PairRequest(phoneId: phoneId, phoneName: phoneName), authorised: false)
    }

    func confirmPairing(_ pairingId: String) async throws -> PairStatus {
        let body: PairStatusBody = try await send("POST", "v1/pair/\(pairingId)/confirm", authorised: false)
        return try body.decoded()
    }

    func pendingWalks() async throws -> [WalkSummary] {
        let list: WalkList = try await send("GET", "v1/walks")
        return list.walks
    }

    func live() async throws -> LiveState {
        try await send("GET", "v1/live")
    }

    func cue(line: String, detail: String) async throws -> CueReply {
        try await send("POST", "v1/cue", body: CueRequest(line: line, detail: detail))
    }

    func history() async throws -> [WalkSummary] {
        let list: WalkList = try await send("GET", "v1/history")
        return list.walks
    }

    func walk(_ id: UUID) async throws -> WalkDetail {
        try await send("GET", "v1/walks/\(id.uuidString.lowercased())")
    }

    func markSaved(_ id: UUID, healthId: UUID?) async throws {
        try await sendNoContent("POST", "v1/walks/\(id.uuidString.lowercased())/saved",
                                body: SavedBody(healthId: healthId?.uuidString))
    }

    func putProfile(_ profile: ProfileUpdate) async throws {
        try await sendNoContent("PUT", "v1/profile", body: profile)
    }

    func putRoutes(_ routes: [RoutePayload]) async throws {
        try await sendNoContent("PUT", "v1/routes", body: RoutesBody(routes: routes))
    }

    func unpair() async throws {
        try await sendNoContent("DELETE", "v1/pair", body: Optional<SavedBody>.none)
    }

    // MARK: - Plumbing

    private func request(_ method: String, _ path: String, body: (some Encodable)?, authorised: Bool) throws -> URLRequest {
        var req = URLRequest(url: baseURL.appending(path: path))
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.httpBody = try JSONEncoder().encode(body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if authorised {
            guard let token else { throw ConsoleError.unauthorised }
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return req
    }

    private func send<T: Decodable>(_ method: String, _ path: String, body: (some Encodable)? = Optional<SavedBody>.none,
                                    authorised: Bool = true) async throws -> T {
        let data = try await exchange(request(method, path, body: body, authorised: authorised))
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            log.error("\(method, privacy: .public) \(path, privacy: .public): undecodable reply: \(error.localizedDescription, privacy: .public)")
            throw ConsoleError.malformed(String(describing: T.self))
        }
    }

    private func sendNoContent(_ method: String, _ path: String, body: (some Encodable)?) async throws {
        _ = try await exchange(request(method, path, body: body, authorised: true))
    }

    private func exchange(_ req: URLRequest) async throws -> Data {
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            log.notice("\(req.httpMethod ?? "", privacy: .public) \(req.url?.path() ?? "", privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            throw ConsoleError.unreachable
        }
        guard let http = response as? HTTPURLResponse else { throw ConsoleError.unreachable }
        guard (200..<300).contains(http.statusCode) else {
            let body = try? JSONDecoder().decode(ErrorBody.self, from: data)
            let code = body?.error ?? "unknown"
            switch (http.statusCode, code) {
            case (401, _): throw ConsoleError.unauthorised
            case (409, "not_pairing"): throw ConsoleError.notPairing
            case (403, "refused"): throw ConsoleError.refused
            case (410, _): throw ConsoleError.expired
            default:
                // The console words its own refusals ("Finish the walk first…"); show those as they are.
                if let message = body?.message, !message.isEmpty { throw ConsoleError.said(message) }
                throw ConsoleError.server(status: http.statusCode, code: code)
            }
        }
        return data
    }
}
