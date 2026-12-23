import MaclovingKit
import MaclovingOnboarding
import MurmuraCore
import SwiftUI

@main
struct MurmuraApp: App {
    static let mixerWindowID = "mixer"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var macloving = Macloving(appSlug: AppIdentity.slug)
    @State private var model = AppModel.shared

    var body: some Scene {
        Window(AppIdentity.name, id: Self.mixerWindowID) {
            MixerView()
                .environment(model)
                .onAppear {
                    if !AppDelegate.isSnapshotRun && !AppDelegate.isTesting { Onboarding.showIfNeeded(model: model) }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .defaultSize(Metrics.defaultWindow)
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(AppDelegate.launchedAtLogin || AppDelegate.isSnapshotRun || AppDelegate.isTesting ? .suppressed : .presented)
        .commands {
            MaclovingCommands(macloving: macloving)
            MurmuraCommands(model: model)
            CommandGroup(after: .help) {
                Button(MaclovingOnboarding.welcomeTitle) { Onboarding.show(model: model) }
            }
        }

        Settings {
            SettingsView().environment(model)
        }

        MenuBarExtra {
            MenuBarPanel().environment(model)
        } label: {
            Image(nsImage: MenuBarIcon.image(playing: model.isPlaying))
                .accessibilityLabel(model.isPlaying ? "Murmura, playing \(model.current.name)" : "Murmura")
        }
        .menuBarExtraStyle(.window)
    }
}

/// The app's own menus. Every command has its shortcut here.
struct MurmuraCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    private var undo: UndoManager? { NSApp.keyWindow?.undoManager }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Mix") { openMixer(); model.newMix(undo: undo) }
                .keyboardShortcut("n").disabled(model.isReadOnly)
            Button("Save as New Mix") { openMixer(); model.saveAsNew(undo: undo) }
                .keyboardShortcut("s", modifiers: [.command, .shift]).disabled(model.isReadOnly)
            Divider()
            Button("Rename Mix…") { openMixer(); model.renamingID = model.current.id }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(model.current.kind != .user || model.isReadOnly)
            Button("Delete Mix") { model.deleteMix(model.current.id, undo: undo) }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(model.current.kind != .user || model.isReadOnly)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Restore Original Levels") { model.restoreOriginal(undo: undo) }
                .disabled(!model.isCurrentEdited)
            Button("Turn Off All Sounds") { model.turnOffAll(undo: undo) }
                .keyboardShortcut("0", modifiers: [.command, .option])
                .disabled(model.current.isSilent)
        }
        CommandMenu("Playback") {
            Button(model.isPlaying ? "Pause" : "Play") { model.togglePlay() }
                .keyboardShortcut("p", modifiers: [.command])
                .disabled(!model.isPlaying && !model.canPlay)
            Divider()
            Button("Next Mix") { model.stepMix(1) }.keyboardShortcut("]", modifiers: .command)
            Button("Previous Mix") { model.stepMix(-1) }.keyboardShortcut("[", modifiers: .command)
            Divider()
            Button("Volume Up") { model.volume = min(1, model.volume + 0.1) }.keyboardShortcut(.upArrow, modifiers: .command)
            Button("Volume Down") { model.volume = max(0, model.volume - 0.1) }.keyboardShortcut(.downArrow, modifiers: .command)
            Toggle("Drift", isOn: Binding(get: { model.drift }, set: { model.drift = $0 }))
                .keyboardShortcut("d", modifiers: [.command, .option])
            Divider()
            Menu("Timer") { TimerMenuItems(askingCustom: .constant(false)).environment(model) }
            Menu("Output") { OutputMenuItems().environment(model) }
        }
        CommandGroup(before: .windowList) {
            Button("Mixer") { openMixer() }.keyboardShortcut("0", modifiers: .command)
        }
    }

    private func openMixer() {
        openWindow(id: MurmuraApp.mixerWindowID)
        NSApp.activate()
    }
}
