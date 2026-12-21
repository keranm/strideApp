//
//  FormView.swift
//  Your form, from ten-second looks with the camera. Measured on the phone,
//  kept as numbers, compared with last time.
//

import SwiftUI

struct FormView: View {
    @Environment(AppModel.self) private var model
    @State private var looking = false

    var body: some View {
        NavigationStack {
            ScrollView {
                ZStack(alignment: .top) {
                    Hero(image: "HeroStride", height: 220, opacity: 0.6)
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Form").font(.system(size: 34, weight: .bold))
                            Text("Ten seconds side-on, measured on this phone").font(.subheadline).foregroundStyle(Color.inkSoft)
                        }
                        .rise(0)

                        Button { looking = true } label: {
                            HStack(spacing: 14) {
                                FeatureTile(name: "IconCamera", size: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Take a look").font(.headline).foregroundStyle(Color.ink)
                                    Text("Prop the phone beside the treadmill, whole body in view")
                                        .font(.footnote).foregroundStyle(Color.inkSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Color.inkSecondary)
                            }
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
                            Label("Film yourself on the belt at your usual pace. Cadence, landing, knee, lean, head and bounce, with one thing to work on.",
                                  systemImage: "figure.run")
                                .font(.subheadline).foregroundStyle(Color.inkSecondary)
                                .card(padding: 14)
                                .rise(2)
                        }

                        Label("Only the measurements are kept. No video is saved or sent anywhere.", systemImage: "lock")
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
            .fullScreenCover(isPresented: $looking) { FormCaptureView() }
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
                Text(FormReportView.when(report)).font(.footnote).foregroundStyle(Color.inkSecondary)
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
