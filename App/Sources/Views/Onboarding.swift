import MaclovingOnboarding
import MurmuraCore
import SwiftUI

/// First-run onboarding: the shared Macloving template in Murmura's look, four pages with one job each.
@MainActor
enum Onboarding {
    static var style: OnboardingStyle {
        var s = OnboardingStyle()
        s.titleFont = Typeface.font(.onboardingTitle)
        s.messageFont = Font(Typeface.nsFont(family: "Karla", size: 15, weight: 400))
        s.itemTitleFont = Typeface.font(.emphasis)
        s.bodyFont = Typeface.font(.body)
        s.noteFont = Typeface.font(.caption)
        s.keyFont = Font(Typeface.nsFont(family: "Karla", size: 17, weight: 500))
        s.primaryText = Ink.text
        s.secondaryText = Ink.text2
        s.accent = Ink.sun
        s.groupBackground = Ink.surface
        s.separator = Ink.hairline
        s.cornerRadius = Radius.card
        s.background = AnyView(Ink.sky)
        s.primaryButton = OnboardingButtonStyle(PillButtonStyle(kind: .primary))
        s.secondaryButton = OnboardingButtonStyle(PillButtonStyle(kind: .secondary))
        return s
    }

    static func showIfNeeded(model: AppModel) {
        MaclovingOnboarding.showIfNeeded(style: style) { pages(model: model) }
    }

    static func show(model: AppModel) {
        MaclovingOnboarding.show(style: style) { pages(model: model) }
    }

    @OnboardingBuilder
    static func pages(model: AppModel) -> [OnboardingPage] {
        OnboardingPage.welcome(
            title: "Welcome to Murmura",
            message: "Mix rain, wind, a café, a fire, waves, a train and coloured noise into the room you work best in."
        ) {
            OnboardingBands()
        }
        OnboardingPage.shortcut(
            title: "Play and pause from anywhere",
            message: "Use this shortcut in any app. The play key on your keyboard works too.",
            keys: keys(model.shortcut),
            note: "Click the shortcut to change it."
        ) {
            ShortcutRecorder(shortcut: Binding(get: { model.shortcut }, set: { model.shortcut = $0 }))
                .environment(\.typeScale, 1)
        }
        OnboardingPage.choices(
            title: "Choose how it starts",
            message: "You can change these any time in Settings.",
            symbol: OnboardingSymbol("switch.2"),
            toggles: [
                OnboardingToggle("Open at login", detail: "Murmura waits in the menu bar.",
                                 isOn: Binding(get: { model.openAtLogin }, set: { model.openAtLogin = $0 })),
                OnboardingToggle("Resume the last mix", detail: "If it was playing, it fades back in.",
                                 isOn: Binding(get: { model.resumeOnLaunch }, set: { model.resumeOnLaunch = $0 })),
                OnboardingToggle("Pause while the microphone is in use", detail: "For calls. Murmura never listens.",
                                 isOn: Binding(get: { model.pauseForMicrophone }, set: { model.pauseForMicrophone = $0 })),
            ]
        )
        OnboardingPage.done(
            title: "Pick a mix and press Space",
            message: "Drag a band to change its level. Murmura stays in the menu bar when you close the window.",
            finishTitle: "Open Murmura"
        ) {
            OnboardingMenuBarPreview()
        }
    }

    static func keys(_ combo: KeyCombo?) -> [String] {
        guard let combo else { return ["None"] }
        return combo.display.map { String($0) }.reduce(into: [String]()) { parts, ch in
            if "⌃⌥⇧⌘".contains(ch) { parts.append(ch) } else if let last = parts.last, !"⌃⌥⇧⌘".contains(last) {
                parts[parts.count - 1] = last + ch
            } else { parts.append(ch) }
        }
    }
}

/// A small, working piece of the mixer: three bands you can drag (silent here).
struct OnboardingBands: View {
    @State private var levels: [SoundID: Double] = ["rain": 0.62, "fire": 0.34, "brown": 0.2]
    var body: some View {
        VStack(spacing: Metrics.bandGap) {
            ForEach(["rain", "fire", "brown"].compactMap { Catalog.sound(SoundID(rawValue: $0)) }) { sound in
                BandView(sound: sound, level: levels[sound.id] ?? 0, state: .ready) { v, _ in levels[sound.id] = v }
            }
        }
        .frame(maxWidth: 380)
    }
}

/// Where Murmura lives: its menu bar mark beside the current mix.
struct OnboardingMenuBarPreview: View {
    var body: some View {
        HStack(spacing: Space.m) {
            Image(nsImage: MenuBarIcon.image(playing: true))
                .renderingMode(.template)
                .foregroundStyle(Ink.text)
            Rectangle().fill(Ink.hairline).frame(width: 1, height: 18)
            MixSwatch(mix: BuiltInMixes.all[0])
            Text(BuiltInMixes.all[0].name).type(.mixNameStrong)
            Spacer()
            Glyph(.pause, size: 14)
        }
        .foregroundStyle(Ink.text)
        .padding(.horizontal, Space.l)
        .frame(width: 340, height: 48)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Ink.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Ink.hairline))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The Murmura menu bar icon, with the current mix playing")
    }
}
