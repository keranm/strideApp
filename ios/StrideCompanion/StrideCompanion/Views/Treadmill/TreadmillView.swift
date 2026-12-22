//
//  TreadmillView.swift
//  The paired treadmill, your profile from Health, and settings.
//

import SwiftUI

struct TreadmillView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmUnpair = false
    @State private var sendingProfile = false
    @State private var importing = false
    @State private var imported: String?

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Treadmill").font(.system(size: 34, weight: .bold)).rise(0)

                machineCard.rise(1)

                VStack(alignment: .leading, spacing: 8) {
                    Text("YOUR PROFILE, FROM HEALTH")
                        .font(.footnote.weight(.semibold)).tracking(0.6)
                        .foregroundStyle(Color.inkSecondary)
                        .padding(.horizontal, 4)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            figure("Weight", model.healthProfile?.weightKg.map { String(format: "%.1f", $0) }, "kg")
                            figure("Age", model.healthProfile?.age.map(String.init), nil)
                            figure("Resting", model.healthProfile?.restingHr.map(String.init), "bpm")
                        }
                        Button {
                            sendingProfile = true
                            Task {
                                await model.reloadHealthProfile()
                                await model.sendProfile()
                                sendingProfile = false
                            }
                        } label: {
                            HStack {
                                if sendingProfile { ProgressView().controlSize(.small) }
                                Text(model.profileSent ? "Sent to the treadmill" : "Send to the treadmill")
                                if model.profileSent && !sendingProfile { Image(systemName: "checkmark") }
                            }
                            .font(.subheadline.weight(.semibold))
                        }
                        .disabled(sendingProfile || model.connection != .connected)
                        Text("Weight sets the energy figure; age and resting heart rate set your heart-rate zones.")
                            .font(.footnote).foregroundStyle(Color.inkSecondary)
                    }
                    .card(padding: 14)
                }
                .rise(2)

                VStack(spacing: 0) {
                    toggleRow(icon: "IconHealth", title: "Save workouts to Apple Health",
                              detail: model.canWriteToHealth ? "Counts toward your Move ring" : "Off for the demo treadmill on a real phone",
                              isOn: $model.saveToHealth)
                        .disabled(!model.canWriteToHealth)
                    Divider().overlay(Color.rule)
                    Button {
                        Task { await model.refresh() }
                    } label: {
                        HStack(spacing: 12) {
                            FeatureTile(name: "IconTreadmill", size: 34)
                            Text("Sync now").foregroundStyle(Color.ink)
                            Spacer()
                            if model.isSyncing { ProgressView() }
                        }
                        .padding(.vertical, 11).padding(.horizontal, 16)
                        .contentShape(.rect)
                    }
                    .buttonStyle(PressStyle())
                    .disabled(model.isSyncing)
                    Divider().overlay(Color.rule)
                    Button {
                        importing = true
                        imported = nil
                        Task {
                            do {
                                let r = try await model.importHistory()
                                imported = Self.describe(r)
                            } catch {
                                imported = error.localizedDescription
                            }
                            importing = false
                        }
                    } label: {
                        HStack(spacing: 12) {
                            FeatureTile(name: "IconHealth", size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bring over older workouts").foregroundStyle(Color.ink)
                                Text(imported ?? "Summaries of walks from before this app. Skips any your Watch already has.")
                                    .font(.footnote).foregroundStyle(Color.inkSecondary)
                                    .contentTransition(.opacity)
                            }
                            Spacer()
                            if importing { ProgressView() }
                        }
                        .padding(.vertical, 11).padding(.horizontal, 16)
                        .contentShape(.rect)
                    }
                    .buttonStyle(PressStyle())
                    .disabled(importing || model.connection != .connected)
                }
                .background(Color.card, in: .rect(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.accent.opacity(0.08)))
                .rise(3)

                Button(role: .destructive) { confirmUnpair = true } label: {
                    Text("Unpair this phone")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color(hex: 0xFF6B85))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.card, in: .rect(cornerRadius: 14))
                }
                .buttonStyle(PressStyle())
                .rise(4)
                .confirmationDialog("Unpair this phone?", isPresented: $confirmUnpair, titleVisibility: .visible) {
                    Button("Unpair", role: .destructive) { Task { await model.unpair() } }
                } message: {
                    Text("Workouts already on this phone stay here. New ones wait on the treadmill until you pair again.")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Color.ground)
        .task { if model.healthProfile == nil { await model.reloadHealthProfile() } }
    }

    private var machineCard: some View {
        ZStack(alignment: .bottomLeading) {
            Hero(image: "HeroRoom", height: 164)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.paired?.model ?? "Treadmill").font(.title3.bold())
                    Text("Paired as \(model.paired?.personName ?? "–")").font(.footnote).foregroundStyle(Color.inkSoft)
                }
                HStack(spacing: 8) {
                    if model.connection == .connected { LiveDot() } else { Circle().fill(Color.inkSecondary).frame(width: 8, height: 8) }
                    Text(connectionText)
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.ultraThinMaterial, in: .capsule)
            }
            .padding(16)
        }
        .frame(height: 164)
        .clipShape(.rect(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.accent.opacity(0.12)))
    }

    static func describe(_ r: AppModel.ImportResult) -> String {
        var parts: [String] = []
        if r.added > 0 { parts.append("\(r.added) added to Apple Health") }
        if r.kept > 0 { parts.append("\(r.kept) kept on this phone") }
        if r.alreadyInHealth > 0 { parts.append("\(r.alreadyInHealth) skipped, already in Health") }
        return parts.isEmpty ? "No older workouts to bring over." : parts.joined(separator: ", ") + "."
    }

    private var connectionText: String {
        switch model.connection {
        case .connected: model.paired?.isDemo == true ? "Demo, inside the app" : "Wi‑Fi connected"
        case .looking: "Looking on Wi‑Fi…"
        case .offline: "Not on this Wi‑Fi"
        case .revoked: "Unpaired on the treadmill"
        case .unpaired: "Not paired"
        }
    }

    private func figure(_ label: String, _ value: String?, _ unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Color.inkSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value ?? "–").font(.system(size: 20, weight: .bold).monospacedDigit())
                if let unit { Text(unit).font(.caption).foregroundStyle(Color.inkSecondary) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toggleRow(icon: String, title: String, detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 12) {
                FeatureTile(name: icon, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(detail).font(.footnote).foregroundStyle(Color.inkSecondary)
                }
            }
        }
        .tint(.good)
        .padding(.vertical, 11).padding(.horizontal, 16)
    }
}
