//
//  StrideCompanionApp.swift
//

import SwiftUI

@main
struct StrideCompanionApp: App {
    @State private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        DebugLaunch.apply()
        #endif
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(.accent)
        }
        .onChange(of: scenePhase) { _, phase in
            // Opening the app always syncs, so a walk is never lost, only late.
            if phase == .active { Task { await model.refresh() } }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var onboarding = PairedConsole.load() == nil
    @State private var tab = RootView.launchTab

    var body: some View {
        ZStack {
            Color.ground.ignoresSafeArea()
            if onboarding {
                PairFlow { onboarding = false }
                    .transition(.opacity)
            } else {
                TabView(selection: $tab) {
                    Tab("Workouts", systemImage: "figure.walk", value: "walks") { WalksView() }
                    Tab("Form", systemImage: "figure.run.square.stack", value: "form") { FormView() }
                    Tab("Routes", systemImage: "mountain.2", value: "routes") { RoutesView() }
                    Tab("Treadmill", systemImage: "figure.walk.treadmill", value: "treadmill") { TreadmillView() }
                }
                .transition(.opacity)
            }
        }
        .animation(Motion.out(0.35), value: onboarding)
        .onChange(of: model.paired == nil) { _, unpaired in
            if unpaired { onboarding = true }
        }
    }
}

extension RootView {
    /// `-tab routes` opens on that tab (debug builds), for screenshots.
    static var launchTab: String {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-tab"), i + 1 < args.count { return args[i + 1] }
        #endif
        return "walks"
    }
}
