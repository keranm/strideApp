//
//  WalkDetailView.swift
//  One walk: the numbers, the hill, and what went to Health.
//

import Charts
import SwiftUI

struct WalkDetailView: View {
    let id: UUID
    @Environment(AppModel.self) private var model

    var body: some View {
        if let record = model.walks.record(id) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(record.summary.title).font(.system(size: 28, weight: .bold))
                        Text(subtitle(record.summary)).font(.subheadline).foregroundStyle(Color.inkSecondary)
                    }
                    .rise(0)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        tile(1, "Distance", Format.km(record.summary.distanceM), "km")
                        tile(2, "Active time", Format.duration(record.summary.activeS), nil)
                        tile(3, "Climb", "\(Int(record.summary.climbM))", "m")
                        tile(4, "Active energy", record.kcal.map { "\(Int($0.rounded()))" } ?? "–", "kcal")
                        tile(5, "Avg heart rate", record.summary.hasHeartRate ? "\(record.summary.avgHr)" : "–", "bpm")
                        tile(6, "Avg speed", String(format: "%.1f", record.summary.averageKph), "km/h")
                    }

                    if record.points.isEmpty {
                        Label("Walked before the treadmill kept second-by-second records, so there's a summary but no chart.",
                              systemImage: "clock.arrow.circlepath")
                            .font(.footnote).foregroundStyle(Color.inkSecondary)
                            .card(padding: 14)
                            .rise(7)
                    } else {
                        HillChart(points: record.points).rise(7)
                    }

                    if record.points.contains(where: { $0.hrBpm > 0 }) {
                        HeartChart(points: record.points).rise(8)
                    }

                    HealthCard(record: record).rise(9)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Color.ground)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("Walk not found", systemImage: "figure.walk")
        }
    }

    private func subtitle(_ s: WalkSummary) -> String {
        let day = Format.day(s.start)
        let times = "\(s.start.formatted(date: .omitted, time: .shortened))–\(s.end.formatted(date: .omitted, time: .shortened))"
        return s.plan.isEmpty ? "\(day), \(times)" : "\(day), \(times) · \(s.machine)"
    }

    private func tile(_ index: Int, _ label: String, _ value: String, _ unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Color.inkSecondary).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(.system(size: 22, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                if let unit { Text(unit).font(.caption).foregroundStyle(Color.inkSecondary) }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.accent.opacity(0.08)))
        .rise(index)
    }
}

/// Incline as a stepped area, speed as a line over it.
private struct HillChart: View {
    let points: [WalkPoint]
    @State private var reveal: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var maxGrade: Double { max(points.map(\.gradePct).max() ?? 1, 1) }
    private var maxSpeed: Double { max(points.map(\.speedKph).max() ?? 1, 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Incline and speed").font(.headline)
                Spacer()
                legend(Color.accent, "Incline", square: true)
                legend(Color.warm, "Speed", square: false)
            }
            Chart {
                ForEach(points, id: \.tS) { p in
                    AreaMark(x: .value("Time", p.tS / 60), y: .value("Incline", p.gradePct))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(LinearGradient(colors: [.accent.opacity(0.55), .accent.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Time", p.tS / 60), y: .value("Incline", p.gradePct), series: .value("Series", "incline"))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(Color.accent)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                    // Speed, scaled onto the incline axis so both fit one chart.
                    LineMark(x: .value("Time", p.tS / 60), y: .value("Speed", p.speedKph / maxSpeed * maxGrade * 0.9),
                             series: .value("Series", "speed"))
                        .foregroundStyle(Color.warm)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisValueLabel { if let m = value.as(Double.self) { Text("\(Int(m)) min") } }
                }
            }
            .frame(height: 120)
            .mask(alignment: .leading) {
                GeometryReader { geo in Rectangle().frame(width: geo.size.width * reveal) }
            }
            HStack {
                Text("Peak \(maxGrade, specifier: "%.1f")% · \(maxSpeed, specifier: "%.1f") km/h")
            }
            .font(.caption).foregroundStyle(Color.inkSecondary)
        }
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Incline peaked at \(Int(maxGrade)) percent, top speed \(String(format: "%.1f", maxSpeed)) kilometres an hour")
        .onAppear {
            if reduceMotion { reveal = 1 } else { withAnimation(Motion.out(0.9).delay(0.35)) { reveal = 1 } }
        }
    }

    private func legend(_ color: Color, _ text: String, square: Bool) -> some View {
        HStack(spacing: 5) {
            if square { RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10) }
            else { Capsule().fill(color).frame(width: 12, height: 2) }
            Text(text)
        }
        .font(.caption).foregroundStyle(Color.inkSecondary)
    }
}

private struct HeartChart: View {
    let points: [WalkPoint]

    var body: some View {
        let beats = points.filter { $0.hrBpm > 0 }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Heart rate").font(.headline)
                Spacer()
                Text("\(beats.map(\.hrBpm).min() ?? 0)–\(beats.map(\.hrBpm).max() ?? 0) bpm")
                    .font(.caption).foregroundStyle(Color.inkSecondary)
            }
            Chart(beats, id: \.tS) { p in
                LineMark(x: .value("Time", p.tS / 60), y: .value("Heart rate", p.hrBpm))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Color.alert)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis(.hidden)
            .frame(height: 80)
        }
        .card()
    }
}

private struct HealthCard: View {
    let record: WalkRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                FeatureTile(name: "IconHealth", size: 30)
                Text("Apple Health").font(.headline)
                Spacer()
                status
                    .contentTransition(.opacity)
                    .animation(Motion.out(0.26), value: record.state)
            }
            HStack(spacing: 18) {
                figure(icon: "flame.fill", color: .alert, label: "Active energy",
                       value: record.kcal.map { "\(Int($0.rounded())) kcal" } ?? "–")
                figure(icon: "figure.walk", color: .good, label: "Active time",
                       value: "\(Int((record.summary.activeS / 60).rounded())) min")
            }
            Text(footnote).font(.footnote).foregroundStyle(Color.inkSecondary)
        }
        .card()
    }

    @ViewBuilder private var status: some View {
        switch record.state {
        case .syncing:
            HStack(spacing: 6) { ProgressView().controlSize(.mini); Text("Saving") }
                .font(.footnote.weight(.semibold)).foregroundStyle(Color.accent)
        case .inHealth:
            Label("Saved", systemImage: "checkmark").font(.footnote.weight(.semibold)).foregroundStyle(Color.good)
        case .onPhone:
            Text("On this phone").font(.footnote.weight(.semibold)).foregroundStyle(Color.inkSecondary)
        case .failed:
            Text("Not saved").font(.footnote.weight(.semibold)).foregroundStyle(Color.warm)
        }
    }

    private var footnote: String {
        switch record.state {
        case .failed(let why): "\(why) It stays on the treadmill and is tried again next sync."
        case .onPhone: "Saving to Health is off, or this workout came from the demo treadmill."
        default: "Indoor workout. Distance from the belt; energy from your weight in Health."
        }
    }

    private func figure(icon: String, color: Color, label: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.16), in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.caption).foregroundStyle(Color.inkSecondary)
                Text(value).font(.body.weight(.bold)).foregroundStyle(color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
