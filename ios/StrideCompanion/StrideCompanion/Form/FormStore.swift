//
//  FormStore.swift
//  Every form look, kept on the phone: the numbers, and two stills each.
//

import Foundation
import Observation

@Observable
final class FormStore {
    private(set) var reports: [FormReport] = []
    private let file = URL.applicationSupportDirectory.appending(path: "form.json")
    static let stills = URL.applicationSupportDirectory.appending(path: "form", directoryHint: .isDirectory)

    static func still(_ name: String) -> URL { stills.appending(path: name) }

    /// Keep the stills a look picked, as files named after it. Returns the look with the file names filled in.
    static func keep(_ images: [Double: Data], for report: FormReport) -> FormReport {
        var report = report
        try? FileManager.default.createDirectory(at: stills, withIntermediateDirectories: true)
        report.snapshots = report.snapshots?.map { snap in
            var snap = snap
            if let data = images[snap.t] {
                let name = "\(report.id.uuidString)-\(snap.kind.rawValue).jpg"
                if (try? data.write(to: still(name), options: [.atomic, .completeFileProtection])) != nil { snap.file = name }
            }
            return snap
        }
        return report
    }

    init() {
        if let data = try? Data(contentsOf: file),
           let saved = try? JSONDecoder().decode([FormReport].self, from: data) {
            reports = saved
        }
    }

    func add(_ report: FormReport) {
        reports.insert(report, at: 0)
        persist()
    }

    func remove(_ id: UUID) {
        for snap in reports.first(where: { $0.id == id })?.snapshots ?? [] {
            if let name = snap.file { try? FileManager.default.removeItem(at: Self.still(name)) }
        }
        reports.removeAll { $0.id == id }
        persist()
    }

    /// The look before this one, for "since last time".
    func previous(to report: FormReport) -> FormReport? {
        reports.first { $0.recordedAt < report.recordedAt }
    }

    private func persist() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(reports).write(to: file, options: .atomic)
    }
}
