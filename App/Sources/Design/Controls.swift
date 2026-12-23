import SwiftUI

// Murmura's own controls: drawn in the app's look, with native roles for VoiceOver and the keyboard.

/// The keyboard focus ring: a 2-point ring in the focus colour, outside the control.
struct FocusRing: ViewModifier {
    var radius: CGFloat
    var inset: CGFloat = -3
    @Environment(\.isFocused) private var isFocused

    func body(content: Content) -> some View {
        content.overlay {
            if isFocused {
                RoundedRectangle(cornerRadius: radius - inset, style: .continuous)
                    .inset(by: inset)
                    .strokeBorder(Ink.focus, lineWidth: Metrics.focusRing)
                    .allowsHitTesting(false)
            }
        }
    }
}

extension View {
    func focusRing(radius: CGFloat, inset: CGFloat = -3) -> some View { modifier(FocusRing(radius: radius, inset: inset)) }
}

/// Pills. `.primary` is the sun colour (one per surface); `.secondary` is a raised pill with a hairline;
/// `.quiet` is text only, for inline actions such as "Restore original".
struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet, destructive }
    var kind: Kind = .secondary
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, kind: kind, compact: compact)
    }

    private struct PillBody: View {
        let configuration: Configuration
        let kind: Kind
        let compact: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.colorSchemeContrast) private var contrast

        var body: some View {
            configuration.label
                .type(kind == .primary ? .emphasis : .label)
                .foregroundStyle(foreground)
                .padding(.horizontal, kind == .quiet ? Space.xs : (compact ? Space.m : Space.l))
                .frame(minHeight: compact ? 24 : Metrics.control)
                .background {
                    Capsule(style: .continuous).fill(background)
                    if kind == .secondary {
                        Capsule(style: .continuous).strokeBorder(Ink.hairline, lineWidth: contrast == .increased ? 1.5 : 1)
                    }
                }
                .opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1) : 0.45)
                .contentShape(Capsule())
                .focusRing(radius: Radius.control)
        }

        var foreground: Color {
            switch kind {
            case .primary: Ink.onSun
            case .secondary, .quiet: Ink.text
            case .destructive: Ink.warning
            }
        }

        var background: Color {
            switch kind {
            case .primary: Ink.sun
            case .secondary: Ink.raised
            case .quiet, .destructive: .clear
            }
        }
    }
}

/// A round button holding one glyph: the play button (large, sun) and small tool buttons.
struct CircleButtonStyle: ButtonStyle {
    var diameter: CGFloat = Metrics.playButton
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        CircleBody(configuration: configuration, diameter: diameter, prominent: prominent)
    }

    private struct CircleBody: View {
        let configuration: Configuration
        let diameter: CGFloat
        let prominent: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .foregroundStyle(prominent ? Ink.onSun : Ink.text)
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(prominent ? Ink.sun : Ink.raised))
                .overlay { if !prominent { Circle().strokeBorder(Ink.hairline) } }
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(Circle())
                .focusRing(radius: diameter / 2)
        }
    }
}

/// A small, borderless glyph button with a hover wash.
struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 26

    func makeBody(configuration: Configuration) -> some View {
        IconBody(configuration: configuration, size: size)
    }

    private struct IconBody: View {
        let configuration: Configuration
        let size: CGFloat
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .foregroundStyle(Ink.text)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                    .fill(hovering || configuration.isPressed ? Ink.raised : .clear))
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
                .focusRing(radius: Radius.row)
        }
    }
}

/// The switch: an outlined track with a text-coloured knob when off; a solid sun track when on.
struct DuskToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        SwitchBody(configuration: configuration)
    }

    private struct SwitchBody: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            Button {
                withAnimation(Motion.respecting(reduceMotion, Motion.select)) { configuration.isOn.toggle() }
            } label: {
                HStack(spacing: Space.m) {
                    configuration.label
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                        Capsule().fill(configuration.isOn ? Ink.sun : Ink.field)
                        Capsule().strokeBorder(configuration.isOn ? Ink.sun : Ink.text2, lineWidth: 1.5)
                        Circle()
                            .fill(configuration.isOn ? Ink.onSun : Ink.text)
                            .padding(4)
                    }
                    .frame(width: 34, height: 20)
                    .focusRing(radius: 10)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isEnabled ? 1 : 0.45)
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
        }
    }
}

/// A horizontal slider: a 3-point rail filled to a round knob. Arrow keys move it by 5%.
struct RailSlider: View {
    @Binding var value: Double
    var label: String
    var valueText: (Double) -> String = { "\(Int(($0 * 100).rounded())) percent" }
    var onEditingChanged: (Bool) -> Void = { _ in }
    @FocusState private var focused: Bool

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width - 14, 1)
            let x = 7 + w * value
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.field).overlay(Capsule().strokeBorder(Ink.hairline))
                    .frame(height: Metrics.rail + 2)
                Capsule().fill(Ink.text).frame(width: x, height: Metrics.rail)
                Circle()
                    .fill(Ink.raised)
                    .overlay(Circle().strokeBorder(Ink.text, lineWidth: 1.5))
                    .frame(width: 14, height: 14)
                    .offset(x: x - 7)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    onEditingChanged(true)
                    value = min(1, max(0, (g.location.x - 7) / w))
                }
                .onEnded { _ in onEditingChanged(false) })
        }
        .frame(height: 20)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .focusRing(radius: 10, inset: -2)
        .onKeyPress(.leftArrow) { value = max(0, value - 0.05); return .handled }
        .onKeyPress(.rightArrow) { value = min(1, value + 0.05); return .handled }
        .accessibilityRepresentation {
            Slider(value: $value, in: 0...1, step: 0.05) { Text(label) }
                .accessibilityValue(valueText(value))
        }
    }
}

/// Two to four side-by-side options in one pill track.
struct SegmentedPicker<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value
    var label: String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { option in
                Button {
                    selection = option.0
                } label: {
                    Text(option.1)
                        .type(.label)
                        .foregroundStyle(selection == option.0 ? Ink.onSun : Ink.text)
                        .padding(.horizontal, Space.m)
                        .frame(minHeight: 24)
                        .background(Capsule().fill(selection == option.0 ? Ink.sun : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .focusRing(radius: 12, inset: -1)
                .accessibilityAddTraits(selection == option.0 ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(Ink.field))
        .overlay(Capsule().strokeBorder(Ink.hairline))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// The label of a native pop-up menu in Murmura's look (the menu itself stays the system's).
struct MenuPillLabel: View {
    let title: String
    var glyph: GlyphName?

    var body: some View {
        HStack(spacing: Space.xs + 2) {
            if let glyph { Glyph(glyph, size: 14) }
            Text(title).type(.label).lineLimit(1).truncationMode(.middle)
            Glyph(.chevronDown, size: 10)
        }
        .foregroundStyle(Ink.text)
        .padding(.horizontal, Space.m)
        .frame(minHeight: Metrics.control)
        .background(Capsule().fill(Ink.raised))
        .overlay(Capsule().strokeBorder(Ink.hairline))
        .contentShape(Capsule())
    }
}

/// A text field in a pill.
struct FieldStyle: ViewModifier {
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .type(.body)
            .foregroundStyle(Ink.text)
            .padding(.horizontal, Space.m)
            .frame(minHeight: Metrics.control)
            .background(Capsule().fill(Ink.field))
            .overlay(Capsule().strokeBorder(focused ? Ink.focus : Ink.hairline, lineWidth: focused ? 2 : 1))
            .focused($focused)
    }
}

extension View {
    func murmuraField() -> some View { modifier(FieldStyle()) }
}

/// A key cap for shortcuts.
struct KeyCap: View {
    let text: String
    var body: some View {
        Text(text)
            .type(.label)
            .foregroundStyle(Ink.text)
            .padding(.horizontal, 7)
            .frame(minWidth: 24, minHeight: 22)
            .background(RoundedRectangle(cornerRadius: 5).fill(Ink.raised))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Ink.hairline))
    }
}

/// A one-line notice above the bands: what happened, and the one thing to do about it.
struct NoticeBar: View {
    let text: String
    var actionTitle: String?
    var action: (() -> Void)?
    var dismiss: (() -> Void)?

    var body: some View {
        HStack(spacing: Space.m) {
            Capsule().fill(Ink.warning).frame(width: 3, height: 18)
            Text(text).type(.body).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.s)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
            }
            if let dismiss {
                Button(action: dismiss) { Glyph(.close, size: 12) }
                    .buttonStyle(IconButtonStyle(size: 22))
                    .accessibilityLabel("Dismiss")
            }
        }
        .padding(.vertical, Space.s)
        .padding(.horizontal, Space.m)
        .fixedSize(horizontal: false, vertical: true)
        .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Ink.raised))
        .overlay(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).strokeBorder(Ink.hairline))
        .accessibilityElement(children: .combine)
    }
}
