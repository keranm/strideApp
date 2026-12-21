//
//  RoutesView.swift
//  Outdoor walks from Health, turned into incline profiles for the treadmill.
//

import SwiftUI

struct RoutesView: View {
    @Environment(AppModel.self) private var model
    @State private var outdoor: [Health.OutdoorWalk] = []
    @State private var loaded = false
    @State private var converting: UUID?
    @State private var noRoute: Set<UUID> = []
    @State private var previewing: Health.OutdoorWalk?

    /// "Sun 14 Dec", or "Today" / "Yesterday".
    static func title(for walk: Health.OutdoorWalk) -> String {
        if Calendar.current.isDateInToday(walk.start) { return "Today" }
        if Calendar.current.isDateInYesterday(walk.start) { return "Yesterday" }
        return walk.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    var body: some View {
        ScrollView {
            ZStack(alignment: .top) {
                Hero(image: "HeroContours", height: 250)
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Routes").font(.system(size: 34, weight: .bold))
                        Text("Your outdoor walks, turned into hills").font(.subheadline).foregroundStyle(Color.inkSoft)
                    }
                    .rise(0)

                    section("On the treadmill", index: 1) {
                        if model.routes.routes.isEmpty {
                            Text("Add an outdoor walk below and it appears on the treadmill under Routes.")
                                .font(.subheadline).foregroundStyle(Color.inkSecondary)
                                .padding(16)
                        } else {
                            ForEach(Array(model.routes.routes.enumerated()), id: \.element.id) { index, route in
                                row(index: index + 2,
                                    values: route.walkedSegments.map(\.incline),
                                    title: route.name,
                                    detail: "\(Format.km(route.distanceM)) km · up to \(Int(route.maxGrade.rounded()))%",
                                    colour: .accent) {
                                    Menu {
                                        Button("Remove from treadmill", systemImage: "trash", role: .destructive) {
                                            model.routes.remove(route.id)
                                            Task { await model.sendRoutes() }
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis").frame(width: 44, height: 44)
                                    }
                                    .accessibilityLabel("Options for \(route.name)")
                                }
                                if index < model.routes.routes.count - 1 { Divider().overlay(Color.rule) }
                            }
                        }
                    }

                    section("From Apple Health", icon: "IconHealth", index: 4) {
                        let candidates = outdoor.filter { !model.routes.contains($0.id) }
                        if !loaded {
                            HStack { ProgressView(); Text("Reading your outdoor walks…").foregroundStyle(Color.inkSecondary) }
                                .padding(16)
                        } else if candidates.isEmpty {
                            Text("Outdoor walks with a route, recorded on your iPhone or Apple Watch, show here.")
                                .font(.subheadline).foregroundStyle(Color.inkSecondary)
                                .padding(16)
                        } else {
                            ForEach(Array(candidates.prefix(12).enumerated()), id: \.element.id) { index, walk in
                                Button { previewing = walk } label: {
                                    row(index: index + 5, values: [], title: Self.title(for: walk),
                                        detail: "\(Format.km(walk.distanceM)) km" + (walk.ascentM.map { " · \(Int($0)) m up" } ?? ""),
                                        colour: .inkSecondary) {
                                        addButton(walk, primary: index == 0)
                                    }
                                    .contentShape(.rect)
                                }
                                .buttonStyle(PressStyle())
                                .accessibilityHint("Shows the route's hills")
                                if index < min(candidates.count, 12) - 1 { Divider().overlay(Color.rule) }
                            }
                        }
                    }

                    Label("Only the incline steps go to the treadmill. Where you walked stays on this phone.", systemImage: "lock")
                        .font(.footnote)
                        .foregroundStyle(Color.inkSoft)
                        .padding(.horizontal, 4)
                        .rise(8)
                }
                .padding(.horizontal, 20)
                .padding(.top, 150)
                .padding(.bottom, 24)
            }
        }
        .background(Color.ground)
        .sheet(item: $previewing) { walk in
            RoutePreview(walk: walk) { profile in
                model.addRoute(from: walk, profile: profile)
                await model.sendRoutes()
            }
            .presentationBackground(Color.ground)
        }
        .task {
            guard !loaded else { return }
            if model.health.isAvailable { try? await model.health.requestAccess() }
            outdoor = await model.health.outdoorWalks()
            withAnimation(Motion.out()) { loaded = true }
        }
    }

    private func section(_ title: String, icon: String? = nil, index: Int, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let icon { FeatureTile(name: icon, size: 24) }
                Text(title).font(.title3.bold())
            }
            .rise(index)
            VStack(spacing: 0) { content() }
                .background(Color.card, in: .rect(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.accent.opacity(0.08)))
        }
    }

    private func row(index: Int, values: [Double], title: String, detail: String, colour: Color,
                     @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 14) {
            if !values.isEmpty {
                Sparkline(values: values, color: colour, delay: 0.3 + Double(index) * 0.06).frame(width: 72, height: 32)
            } else {
                FeatureTile(name: "IconRoutes", size: 36)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.semibold)).lineLimit(1)
                Text(detail).font(.footnote).foregroundStyle(Color.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            trailing()
        }
        .padding(.vertical, 12).padding(.horizontal, 16)
        .rise(index)
    }

    @ViewBuilder private func addButton(_ walk: Health.OutdoorWalk, primary: Bool) -> some View {
        if noRoute.contains(walk.id) {
            Text("No route").font(.footnote).foregroundStyle(Color.inkSecondary)
        } else if converting == walk.id {
            ProgressView().frame(width: 60)
        } else {
            Button("Add") {
                converting = walk.id
                Task {
                    let added = await model.addRoute(from: walk)
                    withAnimation(Motion.out()) {
                        if !added { noRoute.insert(walk.id) }
                        converting = nil
                    }
                }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14).frame(height: 34)
            .foregroundStyle(primary ? Color(hex: 0x04122E) : Color.accent)
            .background(primary ? Color.accent : Color.raised, in: .capsule)
            .buttonStyle(PressStyle())
            .disabled(converting != nil)
        }
    }
}
