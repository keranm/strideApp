//
//  FormReportView.swift
//  One look: every measurement against its target, and the one thing to work on.
//

import SwiftUI

struct FormReportView: View {
    let report: FormReport
    let previous: FormReport?
    var onDone: (() -> Void)? = nil

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    static func when(_ r: FormReport) -> String {
        "\(Format.day(r.recordedAt)), \(r.recordedAt.formatted(date: .omitted, time: .shortened))"
    }

    static func belt(_ r: FormReport) -> String {
        guard let kph = r.beltKph else { return "Belt speed not known" }
        return String(format: "%.1f km/h · %.1f%% incline", kph, r.gradePct ?? 0)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your form").font(.system(size: 28, weight: .bold))
                    Text("\(Self.when(report)) · \(Self.belt(report))").font(.subheadline).foregroundStyle(Color.inkSecondary)
                }
                .rise(0)

                if let focus = FormTargets.focus(for: report) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("ONE THING TO WORK ON").font(.footnote.weight(.semibold)).tracking(0.6).foregroundStyle(Color.accent)
                        Text(focus.name).font(.title2.bold())
                        if let advice = focus.advice { Text(advice).font(.callout).foregroundStyle(Color.inkSoft) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                    .rise(1)
                } else {
                    Label("Everything is in its target range.", systemImage: "checkmark.seal")
                        .font(.headline).foregroundStyle(Color.good)
                        .card(padding: 14).rise(1)
                }

                VStack(spacing: 0) {
                    let metrics = FormTargets.metrics(for: report)
                    ForEach(Array(metrics.enumerated()), id: \.element.id) { i, m in
                        MetricRow(metric: m, before: previous.flatMap { p in FormTargets.metrics(for: p).first { $0.id == m.id } })
                        if i < metrics.count - 1 { Divider().overlay(Color.rule) }
                    }
                }
                .background(Color.card, in: .rect(cornerRadius: 20))
                .rise(2)

                VStack(alignment: .leading, spacing: 6) {
                    detail("Foot lands ahead of hip", String(format: "%.0f cm (%.0f%% of leg)", report.footAheadCm, report.footAheadPctLeg))
                    if let step = report.stepLengthM { detail("Step length", String(format: "%.2f m", step)) }
                    if let elbow = report.elbowDeg { detail("Elbow angle", String(format: "%.0f°", elbow)) }
                    detail("Steps measured", "\(report.steps) in \(Int(report.seconds.rounded())) s")
                }
                .card(padding: 14)
                .rise(3)

                Text(report.heightFromHealth
                     ? String(format: "Centimetres scaled from your height in Health (%.0f cm). Targets from your Antigravity report.", report.heightCm)
                     : "Centimetres assume 175 cm tall; add your height in Health for exact figures. Targets from your Antigravity report.")
                    .font(.footnote).foregroundStyle(Color.inkSecondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Color.ground)
        .toolbar {
            if let onDone {
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: onDone) }
            } else {
                ToolbarItem(placement: .destructiveAction) {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        model.form.remove(report.id)
                        dismiss()
                    }
                }
            }
        }
    }

    private func detail(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Color.inkSecondary)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(Color.ink)
        }
        .font(.subheadline)
    }
}

private struct MetricRow: View {
    let metric: FormMetric
    let before: FormMetric?

    private var colour: Color {
        switch metric.verdict {
        case .good: .good
        case .close: .accent
        case .work: .warm
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(metric.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                Text("Target \(metric.targetText)").font(.caption).foregroundStyle(Color.inkSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(metric.formatted).font(.system(size: 22, weight: .bold).monospacedDigit()).foregroundStyle(colour)
                    if metric.unit != "°" { Text(metric.unit).font(.caption).foregroundStyle(Color.inkSecondary) }
                }
                if let before {
                    Text("was \(before.formatted)").font(.caption).foregroundStyle(Color.inkSecondary)
                }
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }
}
