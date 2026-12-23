import MurmuraCore
import SwiftUI

/// The mixer window: your mixes down the left, the current mix as a dusk horizon of bands on the right.
struct MixerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo

    var body: some View {
        HStack(spacing: 0) {
            MixSidebar()
                .frame(width: Metrics.sidebarWidth)
            Rectangle().fill(Ink.hairline).frame(width: 1)
            VStack(spacing: 0) {
                MixHeader()
                    .padding(.horizontal, Space.xl)
                    .padding(.top, Space.xl)
                    .padding(.bottom, Space.m)
                if !model.notices.isEmpty {
                    VStack(spacing: Space.s) {
                        ForEach(model.notices) { notice in
                            NoticeBar(text: notice.text, actionTitle: notice.actionTitle,
                                      action: notice.action.map { a in { model.perform(a, for: notice) } },
                                      dismiss: { model.dismiss(notice) })
                        }
                    }
                    .padding(.horizontal, Space.xl)
                    .padding(.bottom, Space.m)
                }
                ScrollView {
                    BandStack()
                        .padding(.horizontal, Space.xl)
                        .padding(.bottom, Space.xl)
                }
                .scrollIndicators(.automatic)
                Rectangle().fill(Ink.hairline).frame(height: 1)
                BottomBar()
                    .padding(.horizontal, Space.xl)
                    .frame(height: 56)
                    .background(Ink.surface)
            }
            .background(Ink.sky)
        }
        .background(Ink.sky)
        .foregroundStyle(Ink.text)
        .environment(\.typeScale, model.textSize.scale)
        .frame(minWidth: Metrics.minWindow.width, minHeight: Metrics.minWindow.height)
        .ignoresSafeArea(.container, edges: .top)
        .onKeyPress(.space) { model.togglePlay(); return .handled }
    }
}

/// The bands, grouped, with each group's name in the gutter beside its first band.
struct BandStack: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.groupGap) {
            ForEach(Catalog.groups) { group in
                HStack(alignment: .top, spacing: Space.m) {
                    Text(group.title)
                        .type(.caption)
                        .foregroundStyle(Ink.text2)
                        .frame(width: Metrics.groupGutter - Space.m, alignment: .trailing)
                        .padding(.top, (Metrics.bandHeight - 14) / 2)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: Metrics.bandGap) {
                        ForEach(Catalog.sounds(in: group)) { sound in
                            BandView(sound: sound, level: model.level(sound.id), state: state(sound)) { value, phase in
                                model.setLevel(value, for: sound.id, phase: phase, undo: undo)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(group.title)
            }
        }
    }

    private func state(_ sound: Sound) -> BandView.BandState {
        if let message = model.failed[sound.id] { return .failed(message) }
        if model.preparing.contains(sound.id) { return .preparing }
        return .ready
    }
}

/// The current mix's name, what it holds, the timer and Play.
struct MixHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo

    var body: some View {
        HStack(alignment: .center, spacing: Space.l) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(model.current.name)
                    .type(.title)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: Space.s) {
                    Text(summary).type(.body).foregroundStyle(Ink.text2)
                    if model.isCurrentEdited {
                        Text("·").type(.body).foregroundStyle(Ink.text2).accessibilityHidden(true)
                        Button {
                            model.restoreOriginal(undo: undo)
                        } label: {
                            HStack(spacing: Space.xs) { Glyph(.restore, size: 12); Text("Restore original") }
                        }
                        .buttonStyle(PillButtonStyle(kind: .quiet))
                        .help("Put this built-in mix back to how it came")
                    }
                }
            }
            Spacer(minLength: Space.m)
            TimerControl()
            PlayButton(diameter: Metrics.playButton)
        }
    }

    private var summary: String {
        let n = model.current.activeSounds.count
        if n == 0 { return "No sounds yet. Drag a band to bring one in." }
        return n == 1 ? "1 sound" : "\(n) sounds"
    }
}

struct PlayButton: View {
    @Environment(AppModel.self) private var model
    var diameter: CGFloat

    var body: some View {
        Button { model.togglePlay() } label: {
            Glyph(model.isPlaying ? .pause : .play, size: diameter * 0.4)
                .offset(x: model.isPlaying ? 0 : diameter * 0.03)
        }
        .buttonStyle(CircleButtonStyle(diameter: diameter))
        .disabled(!model.isPlaying && !model.canPlay)
        .help(model.isPlaying ? "Pause (Space)" : (model.playDisabledReason ?? "Play (Space)"))
        .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
        .accessibilityHint(model.isPlaying ? "" : (model.playDisabledReason ?? ""))
    }
}

/// The timer: a native menu of durations; while it runs, its label counts down.
struct TimerControl: View {
    @Environment(AppModel.self) private var model
    @State private var askingCustom = false

    var body: some View {
        Menu {
            TimerMenuItems(askingCustom: $askingCustom)
        } label: {
            label
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .focusRing(radius: Radius.control)
        .accessibilityLabel(accessibilityLabel)
        .sheet(isPresented: $askingCustom) { CustomTimerSheet() }
    }

    @ViewBuilder private var label: some View {
        if let timer = model.timer {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                MenuPillLabel(title: timer.isRunning ? SessionTimer.format(timer.remaining(at: context.date)) : "Paused \(SessionTimer.format(timer.remaining()))",
                              glyph: timer.mode == .sleep ? .sleep : .focus)
                    .monospacedDigit()
            }
        } else {
            MenuPillLabel(title: "Timer", glyph: .timer)
        }
    }

    private var accessibilityLabel: String {
        guard let timer = model.timer else { return "Timer, off" }
        return "\(timer.mode.title), \(SessionTimer.spoken(timer.remaining())) left"
    }
}

struct TimerMenuItems: View {
    @Environment(AppModel.self) private var model
    @Binding var askingCustom: Bool

    var body: some View {
        Section("Fade out and stop after") {
            ForEach(SessionTimer.presetMinutes, id: \.self) { m in
                Button(SessionTimer.spoken(Double(m) * 60)) { model.startTimer(mode: .sleep, minutes: m) }
            }
        }
        Section("Focus period") {
            ForEach([25, 50, 90], id: \.self) { m in
                Button(SessionTimer.spoken(Double(m) * 60)) { model.startTimer(mode: .focus, minutes: m) }
            }
        }
        Divider()
        Button("Custom…") { askingCustom = true }
        if model.timer != nil {
            Button("Cancel Timer") { model.cancelTimer() }
        }
    }
}

struct CustomTimerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = ""
    @State private var mode: SessionTimer.Mode = .sleep

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text("Custom timer").type(.heading)
            SegmentedPicker(options: SessionTimer.Mode.allCases.map { ($0, $0.title) }, selection: $mode, label: "Kind of timer")
            HStack(spacing: Space.s) {
                TextField("Minutes", text: $minutes)
                    .murmuraField()
                    .frame(width: 90)
                    .onSubmit(start)
                    .accessibilityLabel("Minutes")
                Text("minutes").type(.body).foregroundStyle(Ink.text2)
            }
            Text(mode == .sleep ? "Fades out slowly at the end, then stops." : "Plays the whole time, then stops.")
                .type(.caption).foregroundStyle(Ink.text2)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(PillButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Start", action: start).buttonStyle(PillButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction).disabled(value == nil)
            }
        }
        .padding(Space.xl)
        .frame(width: 340)
        .background(Ink.raised)
        .environment(\.typeScale, model.textSize.scale)
        .onAppear { minutes = "\(model.lastTimerMinutes)"; mode = model.lastTimerMode }
    }

    private var value: Int? {
        guard let m = Int(minutes.trimmingCharacters(in: .whitespaces)), (1...720).contains(m) else { return nil }
        return m
    }

    private func start() {
        guard let value else { return }
        model.startTimer(mode: mode, minutes: value)
        dismiss()
    }
}

/// Volume, drift and the output.
struct BottomBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: Space.l) {
            HStack(spacing: Space.s) {
                Glyph(.speaker, size: 14).foregroundStyle(Ink.text2)
                RailSlider(value: $model.volume, label: "Volume")
                    .frame(minWidth: 80, idealWidth: 140, maxWidth: 140)
            }
            Toggle(isOn: $model.drift) {
                HStack(spacing: Space.xs + 2) {
                    Glyph(.drift, size: 14).foregroundStyle(Ink.text2)
                    Text("Drift").type(.label)
                }
            }
            .toggleStyle(DuskToggleStyle())
            .fixedSize()
            .help("Gently moves each level within a small range so the mix never feels like a loop")
            Spacer(minLength: Space.s)
            OutputMenu()
                .layoutPriority(-1)
        }
    }
}

struct OutputMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Menu {
            OutputMenuItems()
        } label: {
            MenuPillLabel(title: model.outputName, glyph: .speaker)
                .foregroundStyle(model.isOutputMissing ? Ink.warning : Ink.text)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .frame(minWidth: 120, maxWidth: 320, alignment: .trailing)
        .fixedSize(horizontal: false, vertical: true)
        .focusRing(radius: Radius.control)
        .accessibilityLabel("Output, \(model.outputName)")
    }
}

struct OutputMenuItems: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Toggle("System Output", isOn: Binding(get: { model.outputUID == nil }, set: { _ in model.selectOutput(uid: nil) }))
        Divider()
        ForEach(model.outputs.devices) { device in
            Toggle(device.name, isOn: Binding(get: { model.outputUID == device.uid }, set: { _ in model.selectOutput(uid: device.uid) }))
        }
    }
}
