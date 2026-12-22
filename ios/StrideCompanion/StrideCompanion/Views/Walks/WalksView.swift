//
//  WalksView.swift
//  This week, and every walk that came from the treadmill.
//

import SwiftUI

struct WalksView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text("Workouts").font(.system(size: 34, weight: .bold))
                        Spacer()
                        ConnectionPill()
                    }
                    .rise(0)

                    WeekCard(week: model.walks.thisWeek(), canWriteToHealth: model.canWriteToHealth && model.saveToHealth)
                        .rise(1)

                    if let problem = model.problem {
                        Label(problem, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(Color.warm)
                    }

                    if model.walks.records.isEmpty {
                        EmptyWalks(syncing: model.isSyncing).rise(2)
                    } else {
                        Text("Recent").font(.title3.bold()).rise(2)
                        VStack(spacing: 0) {
                            ForEach(Array(model.walks.records.prefix(30).enumerated()), id: \.element.id) { index, record in
                                NavigationLink(value: record.id) {
                                    WalkRow(record: record, index: index)
                                }
                                .buttonStyle(PressStyle())
                                .rise(min(index, 6) + 3)
                                if index < min(model.walks.records.count, 30) - 1 {
                                    Divider().overlay(Color.rule)
                                }
                            }
                        }
                        .background(Color.card, in: .rect(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.accent.opacity(0.08)))

                        Text("Workouts done without your phone wait on the treadmill and sync next time you're nearby.")
                            .font(.footnote)
                            .foregroundStyle(Color.inkSecondary)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Color.ground)
            .refreshable { await model.refresh() }
            .navigationDestination(for: UUID.self) { id in WalkDetailView(id: id) }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }
}

struct ConnectionPill: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            switch model.connection {
            case .connected: LiveDot()
            case .looking: ProgressView().controlSize(.mini)
            default: Circle().fill(Color.inkSecondary).frame(width: 8, height: 8)
            }
            Text(text).lineLimit(1)
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(Color.raised, in: .capsule)
        .overlay(Capsule().strokeBorder(Color.accent.opacity(0.14)))
        .animation(Motion.out(), value: model.connection)
    }

    private var text: String {
        let name = model.paired?.model ?? "Treadmill"
        switch model.connection {
        case .connected: return model.paired?.isDemo == true ? "Demo" : "\(name) · Wi‑Fi"
        case .looking: return "Looking…"
        case .offline: return "Not nearby"
        case .revoked: return "Unpaired"
        case .unpaired: return "Not paired"
        }
    }
}

private struct WeekCard: View {
    let week: [WalkRecord]
    let canWriteToHealth: Bool

    private var distance: Double { week.reduce(0) { $0 + $1.summary.distanceM } }
    private var climb: Double { week.reduce(0) { $0 + $1.summary.climbM } }
    private var inHealth: Int { week.filter { if case .inHealth = $0.state { true } else { false } }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week").font(.headline)
                Spacer()
                Text(weekRange).font(.footnote).foregroundStyle(Color.inkSecondary)
            }
            HStack(alignment: .top) {
                stat(value: "\(week.count)", unit: nil, label: week.count == 1 ? "workout" : "workouts")
                stat(value: Format.km(distance), unit: "km", label: "distance")
                stat(value: "\(Int(climb.rounded()))", unit: "m", label: "climbed")
            }
            if !week.isEmpty {
                Divider().overlay(Color.accent.opacity(0.14))
                HStack(spacing: 10) {
                    FeatureTile(name: "IconHealth", size: 26)
                    Text(healthLine).font(.subheadline).foregroundStyle(Color.inkSoft)
                    Spacer()
                    if inHealth == week.count {
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.good)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .background {
            ZStack(alignment: .trailing) {
                Color.card
                Image("HeroStride").resizable().scaledToFill().frame(width: 330).offset(x: 70).opacity(0.55)
                LinearGradient(stops: [.init(color: .card, location: 0.22), .init(color: .card.opacity(0.55), location: 0.62),
                                       .init(color: .card.opacity(0.15), location: 1)], startPoint: .leading, endPoint: .trailing)
            }
            .accessibilityHidden(true)
        }
        .clipShape(.rect(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.accent.opacity(0.12)))
    }

    private var healthLine: String {
        if !canWriteToHealth { return "Kept on this phone" }
        return inHealth == week.count ? "All \(week.count) saved to Apple Health" : "\(inHealth) of \(week.count) in Apple Health"
    }

    private var weekRange: String {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        guard let week = calendar.dateInterval(of: .weekOfYear, for: .now) else { return "" }
        let end = week.end.addingTimeInterval(-1)
        return "\(week.start.formatted(.dateTime.day()))–\(end.formatted(.dateTime.day().month(.abbreviated)))"
    }

    private func stat(value: String, unit: String?, label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 28, weight: .bold).monospacedDigit())
                if let unit { Text(unit).font(.subheadline.weight(.semibold)).foregroundStyle(Color.inkSecondary) }
            }
            Text(label).font(.footnote).foregroundStyle(Color.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WalkRow: View {
    let record: WalkRecord
    let index: Int

    var body: some View {
        HStack(spacing: 12) {
            Sparkline(values: record.points.map(\.gradePct), delay: 0.25 + Double(index) * 0.06)
                .frame(width: 56, height: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(record.summary.title).font(.body.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1)
                Text("\(Format.day(record.summary.start)) · \(Format.km(record.summary.distanceM)) km · \(Int(record.summary.climbM)) m")
                    .font(.footnote).foregroundStyle(Color.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            SyncBadge(state: record.state)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: 0x5D6F9F))
        }
        .padding(.vertical, 13).padding(.leading, 16).padding(.trailing, 14)
        .contentShape(.rect)
    }
}

private struct EmptyWalks: View {
    let syncing: Bool

    var body: some View {
        VStack(spacing: 12) {
            FeatureTile(name: "IconTreadmill", size: 64)
            Text(syncing ? "Checking the treadmill…" : "No workouts yet")
                .font(.headline)
            Text("Use the treadmill as usual. When you finish, the workout comes to this phone and goes into Apple Health.")
                .font(.subheadline)
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .card()
    }
}
