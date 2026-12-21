//
//  DebugLaunch.swift
//  Launch arguments for UI tests and screenshots. Debug builds only.
//
//    -resetState   start as a fresh install: unpaired, no walks, no routes
//    -demoPaired   start already paired with the demo treadmill
//    -tab <name>   open on walks, form, routes or treadmill (see RootView)
//

#if DEBUG
import Foundation

enum DebugLaunch {
    static func apply() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-resetState") {
            PairedConsole.forget()
            for name in ["walks.json", "routes.json"] {
                try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: name))
            }
            for key in ["saveToHealth", "RouteLibrary.sent"] { UserDefaults.standard.removeObject(forKey: key) }
        }
        if args.contains("-demoPaired"), PairedConsole.load() == nil {
            Keychain.save("demo-token")
            PairedConsole(consoleId: PairedConsole.demoId, model: DemoConsole.model, personId: "demo", personName: "You",
                          serviceName: DemoConsole.model, lastURL: nil, isDemo: true).store()
        }
    }
}
#endif
