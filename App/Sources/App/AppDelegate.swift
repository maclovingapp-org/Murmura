import AppKit
import MurmuraCore

/// Launch, the Dock and menu bar while a window is open, and quitting cleanly.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Launched by macOS at login: start quietly in the menu bar.
    static let launchedAtLogin: Bool = {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == kAEOpenApplication
            && event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }()

    /// Running as the unit tests' host: no windows, no onboarding, no hot key.
    static let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    static var isSnapshotRun: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-MurmuraSnapshots") || ProcessInfo.processInfo.arguments.contains("-MurmuraJourney")
        #else
        false
        #endif
    }

    private var observers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = AppModel.shared
        if !Self.isTesting && !Self.isSnapshotRun { model.start() }
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.willCloseNotification, NSWindow.didMiniaturizeNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { AppDelegate.updateActivationPolicy() }
            })
        }
        Self.updateActivationPolicy()
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-MurmuraSnapshots") { Task { await Snapshots.run(model: model) } }
        if args.contains("-MurmuraJourney") { Task { await Journey.run(model: model) } }
        #endif
    }

    /// Murmura is a menu bar app: it shows in the Dock and the menu bar only while one of its windows is open.
    static func updateActivationPolicy() {
        guard !isTesting else { return }
        DispatchQueue.main.async {
            let visible = NSApp.windows.contains { w in
                w.isVisible && w.styleMask.contains(.titled) && !(w is NSPanel) && w.className != "NSStatusBarWindow"
            }
            let wanted: NSApplication.ActivationPolicy = visible ? .regular : .accessory
            if NSApp.activationPolicy() != wanted { NSApp.setActivationPolicy(wanted) }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { true }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.saveNow()
        AppModel.shared.audio.stopNow()
    }
}
