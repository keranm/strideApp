//
//  ConsoleFinder.swift
//  Finds STRIDE consoles on the local network with Bonjour, and turns one into
//  an address the HTTP link can use.
//

import Foundation
import Network
import Observation
import os

struct FoundConsole: Identifiable, Equatable {
    /// The Bonjour service name, which is the machine's name.
    let name: String
    let consoleId: String
    let model: String
    let endpoint: NWEndpoint
    var id: String { name }
}

@Observable
final class ConsoleFinder {
    private(set) var found: [FoundConsole] = []
    private(set) var isSearching = false
    /// Set when iOS refuses Local Network access, or the browser fails.
    private(set) var problem: String?

    private var browser: NWBrowser?
    private let log = Logger(subsystem: "dev.stride.companion", category: "bonjour")

    func start() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Contract.serviceType, domain: nil), using: .tcp)
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated { self?.update(state) }
        }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated { self?.update(results) }
        }
        browser.start(queue: .main)
        self.browser = browser
        isSearching = true
    }

    func stop() {
        browser?.cancel()
        browser = nil
        isSearching = false
    }

    private func update(_ state: NWBrowser.State) {
        switch state {
        case .failed(let error), .waiting(let error):
            log.notice("browser: \(error.localizedDescription, privacy: .public)")
            problem = "Stride needs Local Network access to find your treadmill. Turn it on in Settings → Privacy & Security → Local Network."
        case .ready:
            problem = nil
        default:
            break
        }
    }

    private func update(_ results: Set<NWBrowser.Result>) {
        found = results.compactMap { result in
            guard case let .service(name, _, _, _) = result.endpoint else { return nil }
            var id = name, model = name
            if case let .bonjour(txt) = result.metadata {
                id = txt["id"] ?? name
                model = txt["model"] ?? name
            }
            return FoundConsole(name: name, consoleId: id, model: model, endpoint: result.endpoint)
        }
        .sorted { $0.name < $1.name }
    }

    /// The service's current address, e.g. `http://192.168.0.159:8765/`.
    ///
    /// Bonjour gives a service name, not an address. Connecting resolves it,
    /// and the connection's path then says where it went. IPv4 only, so the URL
    /// never needs an IPv6 zone index.
    static func resolve(_ endpoint: NWEndpoint, timeout: Duration = .seconds(6)) async -> URL? {
        let params = NWParameters.tcp
        if let ip = params.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ip.version = .v4
        }
        let connection = NWConnection(to: endpoint, using: params)
        let once = Once()
        return await withCheckedContinuation { (cont: CheckedContinuation<URL?, Never>) in
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    var url: URL?
                    if case let .hostPort(host, port) = connection.currentPath?.remoteEndpoint {
                        var text = "\(host)"
                        if let zone = text.firstIndex(of: "%") { text = String(text[..<zone]) }
                        url = URL(string: "http://\(text):\(port.rawValue)/")
                    }
                    if once.claim() { cont.resume(returning: url) }
                    connection.cancel()
                case .failed, .cancelled:
                    if once.claim() { cont.resume(returning: nil) }
                default:
                    break
                }
            }
            connection.start(queue: .global(qos: .userInitiated))
            Task {
                try? await Task.sleep(for: timeout)
                if once.claim() { cont.resume(returning: nil) }
                connection.cancel()
            }
        }
    }

    /// Looks a paired console up again by its service name.
    static func endpoint(named name: String) -> NWEndpoint {
        .service(name: name, type: Contract.serviceType, domain: "local.", interface: nil)
    }
}

/// Lets exactly one of several racing callbacks resume a continuation.
nonisolated final class Once: Sendable {
    private let claimed = OSAllocatedUnfairLock(initialState: false)
    func claim() -> Bool {
        claimed.withLock { done in
            if done { return false }
            done = true
            return true
        }
    }
}
