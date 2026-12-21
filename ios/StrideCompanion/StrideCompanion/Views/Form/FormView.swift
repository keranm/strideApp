//
//  FormView.swift
//  Your form. Coach a whole run with the camera watching, or take a quick
//  ten-second look. Measured on the phone, compared with last time.
//

import SwiftUI

struct FormView: View {
    @Environment(AppModel.self) private var model
    @State private var opening: FormCamera.Mode?

    var body: some View {
        NavigationStack {
            ScrollView {
                ZStack(alignment: .top) {
                    Hero(image: "HeroStride", height: 220, opacity: 0.6)
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Form").font(.system(size: 34, weight: .bold))
                            Text("The camera watches you run and the coach talks you through it").font(.subheadline).foregroundStyle(Color.inkSoft)
                        }
                        .rise(0)

                        Button { opening = .run } label: {
                            HStack(spacing: 14) {
                                FeatureTile(name: "IconCamera", size: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Coach my run").font(.headline).foregroundStyle(Color.ink)
                                    Text("Prop the phone side-on, whole body in view. It starts when you do and stops with the belt.")
                                        .font(.footnote).foregroundStyle(Color.inkSecondary)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Color.inkSecondary)
                            }
                            .card(padding: 14)
                        }
                        .buttonStyle(PressStyle())
                        .rise(1)

                        Button { opening = .look } label: {
                            HStack {
                                Label("Quick look, ten seconds", systemImage: "viewfinder").font(.subheadline.weight(.semibold))
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.inkSecondary)
                            }
                            .foregroundStyle(Color.ink)
                            .card(padding: 14)
                        }
                        .buttonStyle(PressStyle())
                        .rise(1)

                        if let latest = model.form.reports.first {
                            Text("Latest").font(.title3.bold()).rise(2)
                            NavigationLink(value: latest.id) {
                                LatestCard(report: latest, previous: model.form.previous(to: latest))
                            }
                            .buttonStyle(PressStyle())
                            .rise(3)

                            if model.form.reports.count > 1 {
                                Text("Earlier").font(.title3.bold()).rise(4)
                                VStack(spacing: 0) {
                                    ForEach(Array(model.form.reports.dropFirst().prefix(20).enumerated()), id: \.element.id) { i, r in
                                        NavigationLink(value: r.id) { HistoryRow(report: r) }
                                            .buttonStyle(PressStyle())
                                        if i < min(model.form.reports.count - 1, 20) - 1 { Divider().overlay(Color.rule) }
                                    }
                                }
                                .background(Color.card, in: .rect(cornerRadius: 20))
                                .rise(5)
                            }
                        } else {
                            Label("Once a week is plenty. Cadence, landing, knee, lean, head and bounce, the one thing to work on and how, with pictures of you against the aim.",
                                  systemImage: "figure.run")
                                .font(.subheadline).foregroundStyle(Color.inkSecondary)
                                .card(padding: 14)
                                .rise(2)
                        }

                        Label("Measured on this phone. No video is saved; only the measurements and a few stills stay here, and nothing is uploaded.", systemImage: "lock")
                            .font(.footnote).foregroundStyle(Color.inkSoft)
                            .padding(.horizontal, 4)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 92)
                    .padding(.bottom, 24)
                }
            }
            .background(Color.ground)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                if let r = model.form.reports.first(where: { $0.id == id }) {
                    FormReportView(report: r, previous: model.form.previous(to: r))
                }
            }
            .fullScreenCover(item: $opening) { mode in FormCaptureView(mode: mode) }
        }
    }
}

private struct LatestCard: View {
    let report: FormReport
    let previous: FormReport?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(Int(report.cadenceSpm.rounded()))").font(.system(size: 40, weight: .bold).monospacedDigit())
                        Text("steps/min").font(.subheadline.weight(.semibold)).foregroundStyle(Color.inkSecondary)
                    }
                    if let previous {
                        let change = report.cadenceSpm - previous.cadenceSpm
                        Text(String(format: "%+.0f since last time", change))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(change >= 0 ? Color.good : Color.warm)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(FormReportView.when(report)).font(.footnote).foregroundStyle(Color.inkSecondary)
                    if report.isRun {
                        Text("Run · \(Int((report.seconds / 60).rounded())) min").font(.footnote).foregroundStyle(Color.inkSecondary)
                    }
                }
            }
            if let focus = FormTargets.focus(for: report) {
                Divider().overlay(Color.rule)
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "scope").foregroundStyle(Color.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Work on: \(focus.name.lowercased())").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                        if let advice = focus.advice {
                            Text(advice).font(.footnote).foregroundStyle(Color.inkSecondary).multilineTextAlignment(.leading)
                        }
                    }
                }
            }
        }
        .card()
    }
}

private struct HistoryRow: View {
    let report: FormReport
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(FormReportView.when(report)).font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                Text(FormReportView.belt(report)).font(.footnote).foregroundStyle(Color.inkSecondary)
            }
            Spacer()
            Text("\(Int(report.cadenceSpm.rounded())) spm").font(.body.monospacedDigit()).foregroundStyle(Color.inkSoft)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.inkSecondary)
        }
        .padding(.vertical, 12).padding(.horizontal, 16)
        .contentShape(.rect)
    }
}

extension FormCamera.Mode: Identifiable {
    var id: Self { self }
}
