import MurmuraCore
import SwiftUI

/// The menu bar panel: play and pause, the current mix's sounds, the mixes, the timer and the volume.
struct MenuBarPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var askingCustom = false

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.m) {
                MixSwatch(mix: model.current)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.current.name).type(.panelTitle).lineLimit(1)
                    Text(status).type(.caption).foregroundStyle(Ink.text2).lineLimit(1)
                }
                Spacer(minLength: Space.s)
                PlayButton(diameter: 36)
            }
            .padding(Space.l)

            if !model.current.activeSounds.isEmpty {
                VStack(spacing: Metrics.bandGap) {
                    ForEach(model.current.activeSounds) { sound in
                        BandView(sound: sound, level: model.level(sound.id), compact: true, state: .ready) { v, phase in
                            model.setLevel(v, for: sound.id, phase: phase, undo: nil)
                        }
                    }
                }
                .padding(.horizontal, Space.l)
                .padding(.bottom, Space.m)
            }

            divider
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.mixes) { mix in
                        Button { model.select(mix.id) } label: {
                            HStack(spacing: Space.m) {
                                MixSwatch(mix: mix, size: CGSize(width: 28, height: 18))
                                Text(mix.name).type(mix.id == model.current.id ? .mixNameStrong : .mixName).lineLimit(1)
                                Spacer()
                                if mix.id == model.current.id { Glyph(.check, size: 12) }
                            }
                            .foregroundStyle(Ink.text)
                            .padding(.horizontal, Space.l)
                            .frame(height: 32)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .focusRing(radius: Radius.row, inset: 2)
                        .accessibilityAddTraits(mix.id == model.current.id ? .isSelected : [])
                    }
                }
                .padding(.vertical, Space.xs)
            }
            .frame(maxHeight: 232)

            divider
            HStack(spacing: Space.m) {
                Glyph(.speaker, size: 14).foregroundStyle(Ink.text2)
                RailSlider(value: $model.volume, label: "Volume")
                Menu { TimerMenuItems(askingCustom: $askingCustom) } label: {
                    MenuPillLabel(title: timerTitle, glyph: .timer)
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Timer")
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.m)

            divider
            HStack(spacing: Space.s) {
                Button("Open Mixer") {
                    openWindow(id: MurmuraApp.mixerWindowID)
                    NSApp.activate()
                }
                .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                Spacer()
                Button { openSettings(); NSApp.activate() } label: { Glyph(.gear, size: 15) }
                    .buttonStyle(IconButtonStyle()).help("Settings").accessibilityLabel("Settings")
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(PillButtonStyle(kind: .quiet, compact: true))
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.m)
        }
        .frame(width: Metrics.panelWidth)
        .background(Ink.sky)
        .foregroundStyle(Ink.text)
        .environment(\.typeScale, model.textSize.scale)
        .sheet(isPresented: $askingCustom) { CustomTimerSheet() }
    }

    private var divider: some View { Rectangle().fill(Ink.hairline).frame(height: 1) }

    private var status: String {
        if model.isPlaying { return model.timer.map { "Playing · stops in \(SessionTimer.format($0.remaining()))" } ?? "Playing" }
        switch model.pauseReason {
        case .microphone?: return "Paused while the microphone is in use"
        case .timer?: return "Stopped by the timer"
        case .outputGone?: return "Paused: output disconnected"
        default: return model.current.isSilent ? "No sounds turned up" : "Paused"
        }
    }

    private var timerTitle: String {
        guard let t = model.timer else { return "Timer" }
        return SessionTimer.format(t.remaining())
    }
}
