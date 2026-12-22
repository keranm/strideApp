//
//  PairFlow.swift
//  Find the treadmill, check the code, wait for Allow, then Health.
//

import SwiftUI

struct PairFlow: View {
    let onFinish: () -> Void

    @Environment(AppModel.self) private var model
    @State private var step: Step = .find
    @State private var error: String?
    @State private var busy: String?
    @State private var showPaired = false

    enum Step {
        case find
        case code(AppModel.PendingPairing)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Hero(image: "HeroPair", height: 300)
            Group {
                switch step {
                case .find: findStep
                case .code(let pending): codeStep(pending)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 196)
        }
        .background(Color.ground)
        .sheet(isPresented: $showPaired) {
            PairedSheet { await finish() }
                .presentationDetents([.medium])
                .presentationBackground(Color.card)
                .interactiveDismissDisabled()
        }
        .onAppear { model.finder.start() }
        .onDisappear { model.finder.stop() }
    }

    // MARK: Step 1: find

    private var findStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            header(step: "Step 1 of 3", title: "Find your treadmill",
                   body: "Open STRIDE on the treadmill, on the same Wi‑Fi as this phone.")
                .rise(0)

            VStack(spacing: 10) {
                ForEach(Array(model.finder.found.enumerated()), id: \.element.id) { index, console in
                    Button { Task { await begin { try await model.startPairing(with: console) } } } label: {
                        HStack(spacing: 12) {
                            FeatureTile(name: "IconTreadmill", size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(console.model).font(.headline).foregroundStyle(Color.ink)
                                Text("On this Wi‑Fi").font(.subheadline).foregroundStyle(Color.inkSecondary)
                            }
                            Spacer()
                            if busy == console.name { ProgressView() } else { LiveDot() }
                        }
                        .card(padding: 14)
                    }
                    .buttonStyle(PressStyle())
                    .rise(index + 1)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if model.finder.found.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView().tint(.accent)
                        Text("Looking on this Wi‑Fi…").foregroundStyle(Color.inkSecondary)
                        Spacer()
                    }
                    .card(padding: 14)
                    .rise(1)
                }
            }
            .animation(Motion.out(), value: model.finder.found)

            if let problem = model.finder.problem ?? error {
                Text(problem).font(.footnote).foregroundStyle(Color.warm)
            }

            Spacer(minLength: 0)

            Button { Task { await begin { try await model.startDemoPairing() } } } label: {
                Text("No treadmill nearby? Try the demo").foregroundStyle(Color.accent)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(PressStyle())
            .padding(.bottom, 12)
        }
    }

    // MARK: Step 2: code

    private func codeStep(_ pending: AppModel.PendingPairing) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            header(step: "Step 2 of 3", title: "Pair with your treadmill",
                   body: "Check the code below matches the one on the treadmill.")
                .rise(0)

            HStack(spacing: 12) {
                FeatureTile(name: "IconTreadmill", size: 44)
                FlowDashes().frame(width: 48, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pending.model).font(.headline)
                    Text("Found on Wi‑Fi").font(.subheadline).foregroundStyle(Color.inkSecondary)
                }
                Spacer()
                LiveDot()
            }
            .card(padding: 14)
            .rise(1)

            VStack(spacing: 12) {
                CodeDigits(code: pending.offer.code)
                Group {
                    if let name = pending.offer.personName {
                        Text("Pairing as \(Text(name).bold())")
                    } else {
                        Text("Then tap your name on the treadmill.")
                    }
                }
                    .font(.subheadline).foregroundStyle(Color.inkSoft)
            }
            .frame(maxWidth: .infinity)
            .rise(2)

            Label {
                Text("This phone sees only your workouts. The belt never starts from your phone: a hand on the console starts every workout.")
            } icon: {
                Image(systemName: "lock").foregroundStyle(Color.inkSecondary)
            }
            .font(.footnote)
            .foregroundStyle(Color.inkSoft)
            .rise(3)

            if let error { Text(error).font(.footnote).foregroundStyle(Color.warm) }

            Spacer(minLength: 0)

            VStack(spacing: 6) {
                Button { Task { await confirm(pending) } } label: {
                    Group {
                        if busy != nil {
                            HStack(spacing: 10) { ProgressView().tint(Color.ground); Text("Tap your name on the treadmill") }
                        } else {
                            Text("Codes match, pair")
                        }
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(Color(hex: 0x04122E))
                    .background(Color.accent, in: .rect(cornerRadius: 16))
                    .shadow(color: Color.accent.opacity(0.28), radius: 14, y: 8)
                }
                .buttonStyle(PressStyle())
                .disabled(busy != nil)

                Button("Not my treadmill") {
                    withAnimation(Motion.out()) { step = .find; error = nil }
                }
                .font(.body.weight(.semibold))
                .frame(minHeight: 44)
            }
            .rise(4)
            .padding(.bottom, 12)
        }
    }

    // MARK: Actions

    private func begin(_ start: @escaping () async throws -> AppModel.PendingPairing) async {
        guard busy == nil else { return }
        busy = "starting"
        error = nil
        defer { busy = nil }
        do {
            let pending = try await start()
            withAnimation(Motion.out(0.35)) { step = .code(pending) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func confirm(_ pending: AppModel.PendingPairing) async {
        busy = "confirming"
        error = nil
        defer { busy = nil }
        do {
            try await model.finishPairing(pending)
            showPaired = true
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Step 3: Health access, then the first sync.
    private func finish() async {
        if model.health.isAvailable { try? await model.health.requestAccess() }
        showPaired = false
        onFinish()
        await model.refresh()
    }

    private func header(step: String, title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(step.uppercased())
                .font(.footnote.weight(.semibold)).tracking(0.6)
                .foregroundStyle(Color.accent)
            Text(title).font(.system(size: 30, weight: .bold)).foregroundStyle(Color.ink)
            Text(body).font(.callout).foregroundStyle(Color.inkSoft)
        }
    }
}

// MARK: - Pieces

/// A photo across the top, fading into the ground, drifting slowly.
struct Hero: View {
    let image: String
    let height: CGFloat
    var opacity: Double = 1
    @State private var drift = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The image fills a fixed frame as an overlay, so its own width never widens the layout around it.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                Image(image)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(drift ? 1.06 : 1)
            }
            .clipped()
            .opacity(opacity)
            .overlay(LinearGradient(stops: [.init(color: .ground.opacity(0.35), location: 0),
                                            .init(color: .clear, location: 0.3),
                                            .init(color: .ground.opacity(0.6), location: 0.72),
                                            .init(color: .ground, location: 1)],
                                    startPoint: .top, endPoint: .bottom))
            .ignoresSafeArea(edges: .top)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 18).repeatForever(autoreverses: true)) { drift = true }
            }
    }
}

/// Dashes flowing from the treadmill towards the phone.
struct FlowDashes: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9
            Path { p in p.move(to: CGPoint(x: 2, y: 5)); p.addLine(to: CGPoint(x: 46, y: 5)) }
                .stroke(Color.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 6], dashPhase: -8 * phase))
        }
        .accessibilityHidden(true)
    }
}

struct CodeDigits: View {
    let code: String
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(code.enumerated()), id: \.offset) { index, digit in
                Text(String(digit))
                    .font(.system(size: 31, weight: .bold).monospacedDigit())
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .background(Color.raised, in: .rect(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accent.opacity(0.18)))
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : 8)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.94)
                    .animation(Motion.out(0.32).delay(0.26 + Double(index) * 0.06), value: shown)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Code \(code.map(String.init).joined(separator: " "))")
        .onAppear { shown = true }
    }
}

struct PairedSheet: View {
    let onContinue: () async -> Void
    @State private var checked = false
    @State private var halo = false
    @State private var working = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 26)
                    .fill(Color.accent)
                    .frame(width: 96, height: 96)
                    .scaleEffect(halo ? 1.6 : 0.9)
                    .opacity(halo ? 0 : 0.5)
                Image("AppMark")
                    .resizable()
                    .frame(width: 96, height: 96)
                    .clipShape(.rect(cornerRadius: 22))
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Color(hex: 0x04122E))
                    .frame(width: 34, height: 34)
                    .background(Color.good, in: .circle)
                    .overlay(Circle().strokeBorder(Color.card, lineWidth: 4))
                    .offset(x: 8, y: 8)
                    .symbolEffect(.bounce, value: checked)
                    .scaleEffect(checked ? 1 : 0.6)
                    .opacity(checked ? 1 : 0)
            }
            .padding(.top, 30)
            Text("Paired").font(.system(size: 26, weight: .bold))
            Text("Your workouts come to this phone after each session. Next, Apple Health asks what Stride may save.")
                .multilineTextAlignment(.center)
                .font(.callout)
                .foregroundStyle(Color.inkSoft)
                .frame(maxWidth: 300)
            Spacer(minLength: 0)
            Button {
                working = true
                Task { await onContinue() }
            } label: {
                Group { if working { ProgressView().tint(Color.ground) } else { Text("Continue") } }
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(Color(hex: 0x04122E))
                    .background(Color.accent, in: .rect(cornerRadius: 16))
            }
            .buttonStyle(PressStyle())
            .disabled(working)
        }
        .padding(24)
        .onAppear {
            withAnimation(Motion.drawer(0.48).delay(0.3)) { checked = true }
            guard !reduceMotion else { return }
            withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 2.4).repeatForever(autoreverses: false).delay(0.5)) { halo = true }
        }
    }
}

/// Shrinks slightly while pressed.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.out(0.14), value: configuration.isPressed)
    }
}
