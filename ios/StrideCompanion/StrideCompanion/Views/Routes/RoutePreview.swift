//
//  RoutePreview.swift
//  An outdoor walk's hills before it goes to the treadmill: the ground as it
//  was, and the incline steps the deck will play.
//

import Charts
import SwiftUI

struct RoutePreview: View {
    let walk: Health.OutdoorWalk
    let onAdd: (RouteProfile) async -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var profile: RouteProfile?
    @State private var loaded = false
    @State private var adding = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(RoutesView.title(for: walk)).font(.system(size: 26, weight: .bold))
                        Text(walk.start.formatted(date: .omitted, time: .shortened) + " · outdoor walk")
                            .font(.subheadline).foregroundStyle(Color.inkSecondary)
                    }

                    if let profile {
                        stats(profile)
                        ElevationChart(profile: profile)
                        InclineChart(segments: profile.segments)
                    } else if loaded {
                        ContentUnavailableView("No route on this walk", systemImage: "location.slash",
                                               description: Text("It was recorded without GPS, so there are no hills to copy."))
                    } else {
                        HStack { ProgressView(); Text("Reading the route…").foregroundStyle(Color.inkSecondary) }
                            .frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(20)
            }
            .background(Color.ground)
            .safeAreaInset(edge: .bottom) {
                if let profile {
                    Button {
                        adding = true
                        Task {
                            await onAdd(profile)
                            dismiss()
                        }
                    } label: {
                        Group { if adding { ProgressView().tint(Color.ground) } else { Text("Add to the treadmill") } }
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .foregroundStyle(Color(hex: 0x04122E))
                            .background(Color.accent, in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(PressStyle())
                    .disabled(adding)
                    .padding(.horizontal, 20).padding(.bottom, 8)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .task {
            profile = await RouteReader(store: model.health.store).profile(forWorkoutId: walk.id)
            withAnimation(Motion.out()) { loaded = true }
        }
    }

    private func stats(_ p: RouteProfile) -> some View {
        HStack(alignment: .top) {
            stat(Format.km(p.distanceM), "km", "distance")
            stat("\(Int((p.barometricClimbM ?? p.climbM).rounded()))", "m", "climbed")
            stat("\(Int((p.segments.map(\.incline).max() ?? 0).rounded()))", "%", "steepest")
        }
        .card(padding: 14)
    }

    private func stat(_ value: String, _ unit: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 24, weight: .bold).monospacedDigit())
                Text(unit).font(.subheadline.weight(.semibold)).foregroundStyle(Color.inkSecondary)
            }
            Text(label).font(.footnote).foregroundStyle(Color.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Height above the start, rebuilt from the 25 m grades the converter keeps.
private struct ElevationChart: View {
    let profile: RouteProfile
    @State private var reveal: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var points: [(km: Double, m: Double)] {
        var height = 0.0
        var out: [(km: Double, m: Double)] = [(0, 0)]
        for (i, grade) in profile.grades.enumerated() {
            height += grade / 100 * RouteConverter.gridM
            out.append((Double(i + 1) * RouteConverter.gridM / 1000, height))
        }
        return out
    }

    var body: some View {
        let pts = points
        let low = pts.map(\.m).min() ?? 0
        let high = pts.map(\.m).max() ?? 0
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Elevation").font(.headline)
                Spacer()
                Text("\(Int((high - low).rounded())) m from lowest to highest")
                    .font(.caption).foregroundStyle(Color.inkSecondary)
            }
            Chart(pts, id: \.km) { p in
                AreaMark(x: .value("km", p.km), yStart: .value("low", low), yEnd: .value("m", p.m))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(LinearGradient(colors: [.accent.opacity(0.5), .accent.opacity(0.03)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("km", p.km), y: .value("m", p.m))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Color.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            .chartYScale(domain: low...(max(high, low + 5)))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { value in
                    AxisGridLine().foregroundStyle(Color.rule)
                    AxisValueLabel { if let km = value.as(Double.self) { Text("\(km, specifier: "%g") km") } }
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(Color.rule)
                    AxisValueLabel { if let m = value.as(Double.self) { Text("\(Int(m - low)) m") } }
                }
            }
            .frame(height: 170)
            .mask(alignment: .leading) {
                GeometryReader { geo in Rectangle().frame(width: geo.size.width * reveal) }
            }
        }
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Elevation varies by \(Int((high - low).rounded())) metres over \(Format.km(profile.distanceM)) kilometres")
        .onAppear {
            if reduceMotion { reveal = 1 } else { withAnimation(Motion.out(0.9).delay(0.15)) { reveal = 1 } }
        }
    }
}

/// What the deck will actually do: whole-percent steps by distance.
private struct InclineChart: View {
    let segments: [RouteSegment]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("On the treadmill").font(.headline)
                Spacer()
                Text("\(segments.count) incline changes").font(.caption).foregroundStyle(Color.inkSecondary)
            }
            Chart {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, s in
                    RectangleMark(xStart: .value("from", s.startM / 1000), xEnd: .value("to", s.endM / 1000),
                                  yStart: .value("zero", 0), yEnd: .value("incline", s.incline))
                        .foregroundStyle(s.incline >= 0 ? Color.warm.opacity(0.75) : Color.good.opacity(0.6))
                }
                RuleMark(y: .value("flat", 0)).foregroundStyle(Color.rule)
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { value in
                    AxisValueLabel { if let km = value.as(Double.self) { Text("\(km, specifier: "%g") km") } }
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(Color.rule)
                    AxisValueLabel { if let g = value.as(Double.self) { Text("\(Int(g))%") } }
                }
            }
            .frame(height: 110)
        }
        .card()
    }
}
