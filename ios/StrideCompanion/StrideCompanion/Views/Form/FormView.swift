//
//  FormView.swift
//  Form coaching isn't built yet (build order steps 6 and 7). This tab says
//  what it will do, rather than showing figures it doesn't have.
//

import SwiftUI

struct FormView: View {
    var body: some View {
        ScrollView {
            ZStack(alignment: .top) {
                Hero(image: "HeroStride", height: 220, opacity: 0.6)
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Form").font(.system(size: 34, weight: .bold))
                        Text("Weekly snapshots of how you walk").font(.subheadline).foregroundStyle(Color.inkSoft)
                    }
                    .rise(0)

                    VStack(alignment: .leading, spacing: 14) {
                        Text("COMING NEXT")
                            .font(.footnote.weight(.semibold)).tracking(0.6)
                            .foregroundStyle(Color.accent)
                        step(1, "IconCamera", "Prop the phone beside the treadmill",
                             "Side on, whole body in view. Once a week is enough.")
                        step(2, "IconRoutes", "Five 10-second clips",
                             "On the flat, on a climb and just after, so the report can compare them.")
                        step(3, "IconMetronome", "One thing to work on",
                             "Cadence, foot landing, head or bounce, measured on this phone. Video never leaves it.")
                    }
                    .card()
                    .rise(1)

                    Text("Until then, every walk's speed, incline and heart rate are saved with it.")
                        .font(.footnote)
                        .foregroundStyle(Color.inkSecondary)
                        .padding(.horizontal, 4)
                        .rise(4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 92)
            }
        }
        .background(Color.ground)
        .scrollBounceBehavior(.basedOnSize)
    }

    private func step(_ index: Int, _ icon: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            FeatureTile(name: icon, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.semibold))
                Text(body).font(.subheadline).foregroundStyle(Color.inkSecondary)
            }
        }
        .rise(index + 1)
    }
}
