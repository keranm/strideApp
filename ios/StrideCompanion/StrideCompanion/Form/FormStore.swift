//
//  FormStore.swift
//  Every form look, kept on the phone as numbers only.
//

import Foundation
import Observation

@Observable
final class FormStore {
    private(set) var reports: [FormReport] = []
    private let file = URL.applicationSupportDirectory.appending(path: "form.json")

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
