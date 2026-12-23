//
//  FormReportView.swift
//  One look: every measurement against its target, and the one thing to work on.
//

import Charts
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
                    Text(report.isRun ? "Your run's form" : "Your form").font(.system(size: 28, weight: .bold))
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

                if let focus = FormTargets.focus(for: report), let guide = FormGuide.for(focus.id) {
                    GuideCard(guide: guide).rise(2)
                }

                ForEach(Array(pictures.enumerated()), id: \.offset) { _, snap in
                    FormSnapshotView(snapshot: snap, report: report)
                }
                if report.isRun, pictures.isEmpty {
                    Label(report.snapshots?.isEmpty == false
                          ? "The pictures from this run were taken while you warmed up and cooled down, so they're left out. Your next run's will be of you running."
                          : "No pictures from this run. They're taken once a minute while you're running in view.",
                          systemImage: "photo")
                        .font(.footnote).foregroundStyle(Color.inkSecondary)
                        .card(padding: 14)
                }

                if report.isRun, let timeline = report.timeline {
                    RunChart(timeline: timeline, cues: report.cues ?? [])
                }

                VStack(spacing: 0) {
                    let metrics = FormTargets.metrics(for: report)
                    ForEach(Array(metrics.enumerated()), id: \.element.id) { i, m in
                        MetricRow(metric: m, before: previous.flatMap { p in FormTargets.metrics(for: p).first { $0.id == m.id } })
                        if i < metrics.count - 1 { Divider().overlay(Color.rule) }
                    }
                }
                .background(Color.card, in: .rect(cornerRadius: 20))

                if let cues = report.cues, !cues.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("What the coach said").font(.headline)
                        ForEach(Array(cues.enumerated()), id: \.offset) { _, cue in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(Duration.seconds(cue.atS).formatted(.time(pattern: .minuteSecond)))
                                    .font(.footnote.monospacedDigit()).foregroundStyle(Color.inkSecondary)
                                Text(cue.line).font(.footnote).foregroundStyle(Color.inkSoft)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(padding: 14)
                }

                VStack(alignment: .leading, spacing: 6) {
                    detail("Foot lands ahead of hip", String(format: "%.0f cm (%.0f%% of leg)", report.footAheadCm, report.footAheadPctLeg))
                    if let step = report.stepLengthM { detail("Step length", String(format: "%.2f m", step)) }
                    if let elbow = report.elbowDeg { detail("Elbow angle", String(format: "%.0f°", elbow)) }
                    detail("Steps measured", "\(report.steps) in \(Duration.seconds(report.runSeconds ?? report.seconds).formatted(.time(pattern: .minuteSecond)))")
                }
                .card(padding: 14)
                .rise(3)

                Text(report.heightFromHealth
                     ? String(format: "Centimetres scaled from your height in Health (%.0f cm). Targets are general guides for easy running.", report.heightCm)
                     : "Centimetres assume 175 cm tall; add your height in Health for exact figures. Targets are general guides for easy running.")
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

    /// A run's pictures say when they were taken. Older ones don't: those came from the warm-up and cool-down.
    private var pictures: [FormSnapshot] {
        (report.snapshots ?? []).filter { !report.isRun || $0.atS != nil }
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

extension FormMetric.Verdict {
    var colour: Color {
        switch self {
        case .good: .good
        case .close: .accent
        case .work: .warm
        }
    }
}

private struct MetricRow: View {
    let metric: FormMetric
    let before: FormMetric?

    private var colour: Color { metric.verdict.colour }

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

/// How to change the one thing: what it is, why, the steps, a drill, and what right feels like.
private struct GuideCard: View {
    let guide: FormGuide
    @State private var open = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(Motion.out(0.25)) { open.toggle() } } label: {
                HStack {
                    Text("How to fix it: \(guide.title.lowercased())").font(.headline).foregroundStyle(Color.ink)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.down").rotationEffect(.degrees(open ? 0 : -90))
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            .buttonStyle(.plain)
            if open {
                Text(guide.what).font(.subheadline).foregroundStyle(Color.inkSoft)
                Text(guide.why).font(.subheadline).foregroundStyle(Color.inkSoft)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(guide.how.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(i + 1)").font(.footnote.weight(.bold).monospacedDigit())
                                .frame(width: 22, height: 22).background(Color.accent.opacity(0.18), in: .circle)
                                .foregroundStyle(Color.accent)
                            Text(step).font(.subheadline).foregroundStyle(Color.ink)
                        }
                    }
                }
                section("On the treadmill", guide.drill, "figure.run")
                section("When it's right", guide.feel, "ear")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func section(_ title: String, _ body: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon).font(.footnote.weight(.semibold)).foregroundStyle(Color.accent)
            Text(body).font(.subheadline).foregroundStyle(Color.inkSoft)
        }
    }
}

/// One measurement across the run, with its target band, the incline behind
/// it, and a mark where the coach spoke.
private struct RunChart: View {
    let timeline: [FormSample]
    let cues: [FormCue]
    @State private var pick = "cadence"

    private static let choices: [(id: String, name: String)] = [
        ("cadence", "Cadence"), ("shin", "Shin"), ("knee", "Knee"), ("head", "Head"), ("bounce", "Bounce"), ("trunk", "Lean"),
    ]

    private func value(_ s: FormSample) -> Double {
        switch pick {
        case "shin": s.shinDeg
        case "knee": s.kneeBendDeg
        case "head": s.headDeg
        case "bounce": s.bounceCm
        case "trunk": s.trunkLeanDeg
        default: s.cadenceSpm
        }
    }

    private var band: ClosedRange<Double> {
        switch pick {
        case "shin": 0...5
        case "knee": 16...22
        case "head": -5...15
        case "bounce": 6...8
        case "trunk": 5...10
        default: 158...168
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Through the run").font(.headline)
            // Six names don't fit a segmented control without cutting them short.
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Self.choices, id: \.id) { choice in
                        Button { pick = choice.id } label: {
                            Text(choice.name).font(.subheadline.weight(.semibold))
                                .foregroundStyle(pick == choice.id ? Color(hex: 0x04122E) : Color.inkSoft)
                                .padding(.horizontal, 14).frame(minHeight: 36)
                                .background(pick == choice.id ? Color.accent : Color.white.opacity(0.08), in: .capsule)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityAddTraits(pick == choice.id ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            Chart {
                ForEach(Array(outside.enumerated()), id: \.offset) { _, span in
                    RectangleMark(xStart: .value("Start", span.lowerBound / 60), xEnd: .value("End", span.upperBound / 60))
                        .foregroundStyle(Color.white.opacity(0.07))
                }
                RectangleMark(xStart: .value("Start", 0), xEnd: .value("End", (timeline.last?.atS ?? 0) / 60),
                              yStart: .value("Low", band.lowerBound), yEnd: .value("High", band.upperBound))
                    .foregroundStyle(Color.good.opacity(0.15))
                ForEach(Array(timeline.enumerated()), id: \.offset) { _, s in
                    LineMark(x: .value("Minutes", s.atS / 60), y: .value("Value", value(s)))
                        .foregroundStyle(Color.accent)
                        .interpolationMethod(.monotone)
                }
                ForEach(Array(cues.enumerated()), id: \.offset) { _, c in
                    RuleMark(x: .value("Cue", c.atS / 60))
                        .foregroundStyle(Color.warm.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .chartXAxisLabel("minutes")
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 180)
            .animation(Motion.out(0.25), value: pick)
            if timeline.contains(where: { ($0.gradePct ?? 0) >= 5 }) {
                Text(hillNote).font(.footnote).foregroundStyle(Color.inkSecondary)
            }
            Text("Green: the target. Dashed orange: where the coach spoke." + (outside.isEmpty ? "" : " Shaded: warm-up, cool-down and breaks, not counted."))
                .font(.caption).foregroundStyle(Color.inkSecondary)
        }
        .card()
    }

    /// The stretches that weren't the run, joined up, in seconds.
    private var outside: [ClosedRange<Double>] {
        var spans: [ClosedRange<Double>] = []
        for (i, s) in timeline.enumerated() where (s.stage ?? .run) != .run {
            let end = i + 1 < timeline.count ? timeline[i + 1].atS : s.atS + 15
            if let last = spans.last, last.upperBound >= s.atS { spans[spans.count - 1] = last.lowerBound...max(end, last.upperBound) }
            else { spans.append(s.atS...max(end, s.atS)) }
        }
        return spans
    }

    /// On a run with a hill: the same measure on the flat and on the climb.
    private var hillNote: String {
        let hill = timeline.filter { ($0.stage ?? .run) == .run && ($0.gradePct ?? 0) >= 5 }.map(value)
        let flat = timeline.filter { ($0.stage ?? .run) == .run && ($0.gradePct ?? 0) < 5 }.map(value)
        guard let h = FormAnalysis.median(hill), let f = FormAnalysis.median(flat) else { return "" }
        return String(format: "On the flat %.0f, on the climb %.0f.", f, h)
    }
}
