//
//  AppModel.swift
//  The app's state: which treadmill, whether it's reachable, and moving walks
//  from it into Health.
//

import Foundation
import Observation
import UIKit
import os

@Observable
final class AppModel {
    enum Connection: Equatable {
        case unpaired
        case looking
        case connected
        case offline
        /// Unpaired on the treadmill; the token no longer works.
        case revoked
    }

    private(set) var paired: PairedConsole?
    private(set) var connection: Connection
    private(set) var isSyncing = false
    private(set) var problem: String?
    private(set) var healthProfile: Health.Profile?
    private(set) var profileSent = false

    var saveToHealth: Bool {
        didSet { UserDefaults.standard.set(saveToHealth, forKey: "saveToHealth") }
    }

    let walks = WalkStore()
    let form = FormStore()
    let routes = RouteLibrary()
    let health = Health()
    let finder = ConsoleFinder()

    private var link: ConsoleLink?
    private let log = Logger(subsystem: "dev.stride.companion", category: "app")

    init() {
        let paired = PairedConsole.load()
        self.paired = paired
        connection = paired == nil ? .unpaired : .looking
        saveToHealth = UserDefaults.standard.object(forKey: "saveToHealth") as? Bool ?? true
        if paired?.isDemo != true { walks.removeDemoWalks() }
    }

    /// Made-up walks never go into a real Health database.
    var canWriteToHealth: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        paired?.isDemo != true
        #endif
    }

    // MARK: - Pairing

    /// A pairing in progress: the link and what the console offered.
    struct PendingPairing {
        fileprivate let link: ConsoleLink
        fileprivate let info: ConsoleInfo
        fileprivate let serviceName: String
        fileprivate let url: URL?
        let offer: PairOffer
        var model: String { info.model }
    }

    private var phoneId: String {
        if let id = UserDefaults.standard.string(forKey: "phoneId") { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "phoneId")
        return id
    }

    func startPairing(with console: FoundConsole) async throws -> PendingPairing {
        guard let url = await ConsoleFinder.resolve(console.endpoint) else { throw ConsoleError.unreachable }
        let link = HTTPConsole(baseURL: url)
        let info = try await link.info()
        let offer = try await link.requestPairing(phoneId: phoneId, phoneName: PhoneName.current)
        return PendingPairing(link: link, info: info, serviceName: console.name, url: url, offer: offer)
    }

    func startDemoPairing() async throws -> PendingPairing {
        let link = DemoConsole()
        let info = try await link.info()
        let offer = try await link.requestPairing(phoneId: phoneId, phoneName: PhoneName.current)
        return PendingPairing(link: link, info: info, serviceName: DemoConsole.model, url: nil, offer: offer)
    }

    /// After "Codes match": waits for Allow on the console.
    func finishPairing(_ pending: PendingPairing) async throws {
        let deadline = Date.now.addingTimeInterval(Double(max(pending.offer.expiresInS, 10)))
        while Date.now < deadline {
            try Task.checkCancellation()
            switch try await pending.link.confirmPairing(pending.offer.pairingId) {
            case .waiting:
                try await Task.sleep(for: .seconds(1))
            case .paired(let token, let personId, let personName):
                Keychain.save(token)
                pending.link.token = token
                let console = PairedConsole(consoleId: pending.info.consoleId, model: pending.info.model,
                                            personId: personId ?? pending.offer.personId ?? "",
                                            personName: personName ?? pending.offer.personName ?? "You",
                                            serviceName: pending.serviceName, lastURL: pending.url,
                                            isDemo: pending.info.consoleId == PairedConsole.demoId)
                console.store()
                if !console.isDemo { walks.removeDemoWalks() }
                paired = console
                link = pending.link
                connection = .connected
                problem = nil
                profileSent = false
                return
            }
        }
        throw ConsoleError.expired
    }

    func unpair() async {
        if connection == .connected { try? await link?.unpair() }
        PairedConsole.forget()
        routes.markSent()
        paired = nil
        link = nil
        connection = .unpaired
        problem = nil
    }

    // MARK: - Connecting and syncing

    /// Finds the paired treadmill again and syncs. Called whenever the app opens.
    func refresh() async {
        guard let paired else { return }
        if link == nil || connection != .connected {
            await connect(paired)
        }
        guard connection == .connected else { return }
        await sync()
        await sendProfileIfNeeded()
        await sendRoutesIfNeeded()
    }

    private func connect(_ paired: PairedConsole) async {
        connection = .looking
        if paired.isDemo {
            let demo = DemoConsole()
            demo.token = Keychain.load()
            link = demo
            connection = .connected
            return
        }
        var candidates: [URL] = []
        if let url = await ConsoleFinder.resolve(ConsoleFinder.endpoint(named: paired.serviceName)) { candidates.append(url) }
        if let last = paired.lastURL, !candidates.contains(last) { candidates.append(last) }
        for url in candidates {
            let http = HTTPConsole(baseURL: url, token: Keychain.load())
            guard let info = try? await http.info(), info.consoleId == paired.consoleId else { continue }
            link = http
            connection = .connected
            if url != paired.lastURL {
                var updated = paired
                updated.lastURL = url
                updated.store()
                self.paired = updated
            }
            return
        }
        connection = .offline
    }

    func sync() async {
        guard let link, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        if saveToHealth && canWriteToHealth && health.isAvailable {
            try? await health.requestAccess()
            if healthProfile == nil { healthProfile = await health.profile() }
        }
        do {
            for summary in try await link.pendingWalks() {
                try await receive(summary, from: link)
            }
            problem = nil
        } catch ConsoleError.unauthorised {
            connection = .revoked
        } catch {
            log.notice("sync stopped: \(error.localizedDescription, privacy: .public)")
            problem = error.localizedDescription
            if case ConsoleError.unreachable = error { connection = .offline }
        }
    }

    private func receive(_ summary: WalkSummary, from link: ConsoleLink) async throws {
        // Already saved, but the console never heard: just tell it again.
        if let known = walks.record(summary.id) {
            switch known.state {
            case .inHealth(let id):
                try await link.markSaved(summary.id, healthId: id)
                return
            case .onPhone:
                try await link.markSaved(summary.id, healthId: nil)
                return
            case .syncing, .failed:
                break
            }
        }

        let detail = try await link.walk(summary.id)
        let rows = try detail.trace.decodedRows()
        let plan = try WorkoutPlan.make(from: detail, weightKg: healthProfile?.weightKg)
        var record = WalkRecord(summary: detail.summary, state: .syncing,
                                points: WalkRecord.points(from: rows), kcal: plan.totalKcal)
        walks.upsert(record)

        guard saveToHealth, canWriteToHealth, health.isAvailable else {
            record.state = .onPhone
            walks.upsert(record)
            try await link.markSaved(summary.id, healthId: nil)
            return
        }
        do {
            let workoutId = try await health.save(plan)
            record.state = .inHealth(workoutId)
            walks.upsert(record)
            try await link.markSaved(summary.id, healthId: workoutId)
        } catch let error as ConsoleError {
            throw error
        } catch {
            // Health refused this one. Keep it pending on the console and carry on.
            log.error("Health save failed: \(error.localizedDescription, privacy: .public)")
            walks.setState(.failed(error.localizedDescription), for: summary.id)
        }
    }

    // MARK: - Profile and routes

    func reloadHealthProfile() async {
        guard health.isAvailable else { return }
        try? await health.requestAccess()
        healthProfile = await health.profile()
    }

    func sendProfileIfNeeded() async {
        guard !profileSent else { return }
        await sendProfile()
    }

    func sendProfile() async {
        guard let link, connection == .connected else { return }
        if healthProfile == nil { await reloadHealthProfile() }
        guard let profile = healthProfile, !profile.isEmpty else { return }
        do {
            try await link.putProfile(profile.asUpdate)
            profileSent = true
        } catch {
            problem = error.localizedDescription
        }
    }

    func sendRoutesIfNeeded() async {
        guard routes.needsSending else { return }
        await sendRoutes()
    }

    func sendRoutes() async {
        guard let link, connection == .connected else { return }
        do {
            try await link.putRoutes(routes.routes.map(\.payload))
            routes.markSent()
        } catch {
            problem = error.localizedDescription
        }
    }

    /// Converts an outdoor walk from Health and adds it as a route.
    func addRoute(from walk: Health.OutdoorWalk) async -> Bool {
        let reader = RouteReader(store: health.store)
        guard let profile = await reader.profile(forWorkoutId: walk.id) else { return false }
        addRoute(from: walk, profile: profile)
        await sendRoutes()
        return true
    }

    // MARK: - Form

    /// What the treadmill is doing, or nil when it can't be asked.
    func beltNow() async -> LiveState? {
        guard let link, connection == .connected else { return nil }
        return try? await link.live()
    }

    /// Hand a form cue to the treadmill's coach. Nil when there's no treadmill to ask.
    func sendCue(_ line: String, detail: String) async -> CueReply? {
        guard let link, connection == .connected else { return nil }
        return try? await link.cue(line: line, detail: detail)
    }

    // MARK: - Older walks

    struct ImportResult: Equatable {
        var added = 0
        var alreadyInHealth = 0
        var kept = 0
    }

    /// Brings over walks the console kept only a summary of. Each becomes a
    /// simple workout, unless any workout already covers that time (a Watch
    /// recording the same walk, say), so nothing lands in Health twice.
    func importHistory() async throws -> ImportResult {
        guard let link, connection == .connected else { throw ConsoleError.unreachable }
        await sync()     // full walks first, so their summaries are not imported as well
        let writing = saveToHealth && canWriteToHealth && health.isAvailable
        if writing { try? await health.requestAccess() }
        if healthProfile == nil { healthProfile = await health.profile() }

        var result = ImportResult()
        for summary in try await link.history() {
            if walks.record(summary.id) != nil { continue }
            let plan = WorkoutPlan.summaryOnly(summary, weightKg: healthProfile?.weightKg)
            var record = WalkRecord(summary: summary, state: .onPhone, points: [], kcal: plan.totalKcal)
            if writing {
                if try await health.anyWorkout(overlapping: DateInterval(start: plan.start, end: plan.end)) {
                    result.alreadyInHealth += 1
                    continue
                }
                do {
                    record.state = .inHealth(try await health.save(plan))
                    result.added += 1
                } catch {
                    log.error("import: Health refused \(summary.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
                    continue
                }
            } else {
                result.kept += 1
            }
            walks.upsert(record)
        }
        return result
    }

    /// Keeps an already-converted route (the preview has read it once).
    func addRoute(from walk: Health.OutdoorWalk, profile: RouteProfile) {
        routes.save(SavedRoute(id: walk.id,
                               name: SavedRoute.defaultName(recordedAt: walk.start, distanceM: profile.distanceM),
                               recordedAt: walk.start, distanceM: profile.distanceM,
                               segments: profile.segments, grades: profile.grades))
    }
}
