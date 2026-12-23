import MurmuraCore
import SwiftUI

/// Settings, in Murmura's look: one page of short sections.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                section("Start") {
                    Toggle(isOn: $model.openAtLogin) { label("Open at login", "Murmura starts in the menu bar when you log in.") }
                    Toggle(isOn: $model.resumeOnLaunch) { label("Resume the last mix", "If it was playing when Murmura closed, it fades back in when Murmura opens.") }
                }
                section("Listening") {
                    Toggle(isOn: $model.drift) { label("Drift", "Gently moves each level within a small range, so a mix never feels like a loop.") }
                    Toggle(isOn: $model.pauseForMicrophone) {
                        label("Pause while the microphone is in use", microphoneDetail)
                    }
                    HStack {
                        label("Output", "Murmura can play somewhere other than your other sounds.")
                        Spacer()
                        OutputMenu()
                    }
                }
                section("Shortcut") {
                    HStack(alignment: .center) {
                        label("Play and pause", "Works in every app. The play key on your keyboard works too.")
                        Spacer()
                        ShortcutRecorder(shortcut: $model.shortcut)
                    }
                    if let problem = model.shortcutProblem {
                        Text(problem).type(.caption).foregroundStyle(Ink.warning)
                    }
                }
                section("Text size") {
                    SegmentedPicker(options: TextSize.allCases.map { ($0, $0.title) }, selection: $model.textSize, label: "Text size")
                }
                section("Help") {
                    Button("Show Welcome Again") { Onboarding.show(model: model) }
                        .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                }
            }
            .padding(Space.xl)
        }
        .frame(width: 520, height: 600)
        .background(Ink.sky)
        .foregroundStyle(Ink.text)
        .environment(\.typeScale, model.textSize.scale)
    }

    private var microphoneDetail: String {
        guard model.pauseForMicrophone else { return "For calls and recordings. Murmura only checks whether a microphone is busy; it never listens." }
        return model.microphone.isInUse ? "A microphone is in use now." : "No microphone is in use now."
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text(title).type(.heading).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Space.l) { content() }
                .toggleStyle(DuskToggleStyle())
                .padding(Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Ink.surface))
                .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Ink.hairline))
        }
    }

    private func label(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).type(.emphasis)
            Text(detail).type(.caption).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Click, then press the new shortcut. Escape cancels; Delete clears.
struct ShortcutRecorder: View {
    @Binding var shortcut: KeyCombo?
    @State private var recording = false
    @State private var monitor: Any?
    @State private var hint: String?

    var body: some View {
        HStack(spacing: Space.s) {
            Button {
                recording ? stop() : start()
            } label: {
                Text(recording ? (hint ?? "Type a shortcut") : (shortcut?.display ?? "None"))
                    .type(.label)
                    .frame(minWidth: 96)
            }
            .buttonStyle(PillButtonStyle(kind: recording ? .primary : .secondary, compact: true))
            .accessibilityLabel(recording ? "Recording shortcut" : "Shortcut, \(shortcut?.spoken ?? "none")")
            .accessibilityHint("Click, then press the keys you want.")
            if shortcut != nil && !recording {
                Button { shortcut = nil } label: { Glyph(.close, size: 11) }
                    .buttonStyle(IconButtonStyle(size: 22)).help("Clear the shortcut").accessibilityLabel("Clear shortcut")
            }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        hint = nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { stop(); return nil }               // Escape
            if event.keyCode == 51 { shortcut = nil; stop(); return nil } // Delete
            guard let combo = KeyCombo(event: event) else { return nil }
            if combo.isUsable { shortcut = combo; stop() } else { hint = "Add ⌘, ⌥ or ⌃" }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}
