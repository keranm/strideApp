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
        report.snapshots = report.snapshots?.enumerated().map { i, snap in
            var snap = snap
            if let data = images[snap.t] {
                // Numbered: a run has two of each kind, and one must not overwrite the other.
                let name = "\(report.id.uuidString)-\(i)-\(snap.kind.rawValue).jpg"
                if (try? data.write(to: still(name), options: [.atomic, .completeFileProtection])) != nil { snap.file = name }
            }
            return snap
        }
        return report
    }

    init() {
        if let data = try? Data(contentsOf: file),
           let saved = try? JSONDecoder().decode([FormReport].self, from: data) {
            reports = saved.map(FormRun.restaged)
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

    /// The one before this to compare with: a run with a run, a look with a
    /// look, at something like the same pace. A walk says nothing about a run.
    func previous(to report: FormReport) -> FormReport? {
        Self.comparable(to: report, in: reports)
    }

    nonisolated static func comparable(to report: FormReport, in reports: [FormReport]) -> FormReport? {
        reports.first { r in
            guard r.recordedAt < report.recordedAt, r.isRun == report.isRun,
                  (r.cadenceSpm >= FormStages.runningSpm) == (report.cadenceSpm >= FormStages.runningSpm) else { return false }
            guard let a = r.beltKph, let b = report.beltKph else { return true }
            return abs(a - b) <= max(a, b) * 0.25
        }
    }

    private func persist() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(reports).write(to: file, options: .atomic)
    }
}
