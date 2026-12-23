#if DEBUG
import AppKit
import MaclovingOnboarding
import MurmuraCore
import SwiftUI

/// `-MurmuraSnapshots <folder> [-MurmuraSnapshotOnboarding]`: renders every main surface in light and dark,
/// at the smallest and a normal size, with fixture data, then quits. Windows are drawn almost transparent and
/// never activated, so a run doesn't take focus from anyone.
@MainActor
enum Snapshots {
    static func run(model: AppModel) async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-MurmuraSnapshots"), i + 1 < args.count else { NSApp.terminate(nil); return }
        let folder = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? await Task.sleep(for: .milliseconds(300))

        let appearances: [(String, NSAppearance.Name)] = [("dawn", .aqua), ("dusk", .darkAqua)]
        let contrast: [(String, NSAppearance.Name)] = [("dawn-contrast", .accessibilityHighContrastAqua),
                                                       ("dusk-contrast", .accessibilityHighContrastDarkAqua)]

        // The mixer with a real mix, at a normal and the smallest size.
        model.select("builtin.rainy-study")
        for (label, appearance) in appearances + contrast {
            render(MixerView().environment(model), size: Metrics.defaultWindow, appearance: appearance,
                   to: folder.appendingPathComponent("mixer-normal-\(label).png"))
        }
        for (label, appearance) in appearances {
            render(MixerView().environment(model), size: Metrics.minWindow, appearance: appearance,
                   to: folder.appendingPathComponent("mixer-smallest-\(label).png"))
        }
        // A user's mix with five sounds, playing state and a running timer.
        if let late = model.userMixes.first { model.select(late.id) }
        model.drift = true
        for (label, appearance) in appearances {
            render(MixerView().environment(model), size: Metrics.defaultWindow, appearance: appearance,
                   to: folder.appendingPathComponent("mixer-user-mix-\(label).png"))
            render(MenuBarPanel().environment(model), size: nil, appearance: appearance,
                   to: folder.appendingPathComponent("menu-bar-panel-\(label).png"))
            render(SettingsView().environment(model), size: CGSize(width: 520, height: 600), appearance: appearance,
                   to: folder.appendingPathComponent("settings-\(label).png"))
            render(CustomTimerSheet().environment(model), size: nil, appearance: appearance,
                   to: folder.appendingPathComponent("timer-custom-\(label).png"))
        }
        // Empty and error states.
        model.newMix(undo: nil)
        model.notices = [
            .init(text: "Your mixes file was damaged, so Murmura set it aside and started fresh.", actionTitle: "Show File",
                  action: .showFile(URL(fileURLWithPath: "/tmp"))),
            .init(text: "AirPods Pro was disconnected, so Murmura paused.", actionTitle: "Play on System Output",
                  action: .playOnDefaultOutput),
        ]
        for (label, appearance) in appearances {
            render(MixerView().environment(model), size: Metrics.defaultWindow, appearance: appearance,
                   to: folder.appendingPathComponent("mixer-empty-and-notices-\(label).png"))
        }
        model.notices = []

        if args.contains("-MurmuraSnapshotOnboarding") {
            _ = try? MaclovingOnboarding.writeSnapshots(style: Onboarding.style, to: folder.appendingPathComponent("onboarding")) {
                Onboarding.pages(model: model)
            }
        }
        NSApp.terminate(nil)
    }

    static func render<V: View>(_ view: V, size: CGSize?, appearance: NSAppearance.Name, to url: URL) {
        let host = NSHostingView(rootView: view.environment(\.typeScale, 1))
        let fitting = size ?? host.fittingSize
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: fitting),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.alphaValue = 0.01
        window.contentView = host
        window.orderFrontRegardless()
        host.frame = CGRect(origin: .zero, size: fitting)
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        host.layoutSubtreeIfNeeded()
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
        }
        window.orderOut(nil)
    }
}
#endif
