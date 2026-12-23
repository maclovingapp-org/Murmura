import MurmuraCore
import SwiftUI

/// One sound as a band of dusk colour: the filled length is its level, the light line at the end of the fill is
/// the level marker. Drag or click anywhere on it to set the level; arrow keys move it by 5% (Option: 1%).
struct BandView: View {
    let sound: Sound
    let level: Double
    var compact = false
    let state: BandState
    let onChange: (Double, AppModel.AdjustPhase) -> Void

    enum BandState: Equatable { case ready, preparing, failed(String) }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var dragging = false
    @State private var hovering = false
    @FocusState private var focused: Bool

    private var height: CGFloat { compact ? 30 : Metrics.bandHeight }
    private var tick: CGFloat { compact ? 5 : 6 }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let x = w * level
            ZStack(alignment: .leading) {
                Ink.track(for: sound)
                Ink.fill(for: sound)
                    .frame(width: max(0, x))
                if level > 0 {
                    // The level marker: the light at the end of the fill, drawn as ticks at the band's edges so it
                    // never runs through the sound's name.
                    VStack(spacing: 0) {
                        Rectangle().fill(Ink.horizon).frame(height: tick)
                        Spacer(minLength: 0)
                        Rectangle().fill(Ink.horizon).frame(height: tick)
                    }
                    .frame(width: Metrics.horizonLine)
                    .offset(x: max(0, x - Metrics.horizonLine))
                }
                labels
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.band, style: .continuous))
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: Radius.band, style: .continuous).strokeBorder(Ink.hairline)
                }
            }
            .animation(dragging || reduceMotion ? nil : Motion.mixChange, value: level)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let v = Self.snap(g.location.x / max(w, 1))
                    onChange(v, dragging ? .changed : .began)
                    dragging = true
                }
                .onEnded { g in
                    onChange(Self.snap(g.location.x / max(w, 1)), .ended)
                    dragging = false
                })
            .onHover { hovering = $0 }
            .pointerStyle(.columnResize)
        }
        .frame(height: height)
        .brightness(hovering && !dragging ? 0.03 : 0)
        // VoiceOver sees a real slider: the sound's name, "62 percent" or "Off", increment and decrement by 5%.
        .accessibilityRepresentation {
            Slider(value: Binding(get: { level }, set: { onChange(Self.snap($0), .single) }), in: 0...1, step: 0.05) {
                Text(sound.name)
            }
            .accessibilityValue(accessibilityValue)
            .accessibilityHint("Adjust to change its level.")
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .focusRing(radius: Radius.band, inset: -2)
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            let step = press.modifiers.contains(.option) ? 0.01 : 0.05
            onChange(Self.snap(level + (press.key == .rightArrow ? step : -step)), .single)
            return .handled
        }
        .onKeyPress(keys: [.home, .end]) { press in
            onChange(press.key == .end ? 1 : 0, .single)
            return .handled
        }
        .onKeyPress(.delete) { onChange(0, .single); return .handled }
    }

    private var labels: some View {
        HStack(spacing: Space.s) {
            Text(sound.name)
                .type(compact ? .mixName : .bandName)
                .lineLimit(1)
            Spacer(minLength: Space.s)
            Text(valueText)
                .type(.label)
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(Ink.text)
        .padding(.horizontal, compact ? Space.m : Space.l)
        .allowsHitTesting(false)
    }

    private var valueText: String {
        switch state {
        case .preparing: return "Preparing"
        case .failed: return "Unavailable"
        case .ready: return level > 0 ? "\(LevelCurve.percent(level))" : "Off"
        }
    }

    private var accessibilityValue: String {
        switch state {
        case .preparing: return "\(LevelCurve.percent(level)) percent, preparing"
        case let .failed(message): return "\(LevelCurve.percent(level)) percent. \(message)"
        case .ready: return level > 0 ? "\(LevelCurve.percent(level)) percent" : "Off"
        }
    }

    /// Whole percent steps; anything under 1% is off.
    static func snap(_ v: Double) -> Double {
        let p = (min(1, max(0, v)) * 100).rounded()
        return p < 1 ? 0 : p / 100
    }
}

/// A mix at a glance: its sounds as slivers of their colours, each as long as its level.
struct MixSwatch: View {
    let mix: Mix
    var size = Metrics.swatchSize

    var body: some View {
        let active = mix.activeSounds
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: Radius.swatch, style: .continuous).fill(Ink.field)
            if active.isEmpty {
                RoundedRectangle(cornerRadius: Radius.swatch, style: .continuous)
                    .strokeBorder(Ink.text2, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(active) { sound in
                        Ink.fill(for: sound)
                            .frame(width: max(3, size.width * mix.level(sound.id)))
                            .frame(maxHeight: .infinity)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.swatch, style: .continuous))
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay(RoundedRectangle(cornerRadius: Radius.swatch, style: .continuous).strokeBorder(Ink.hairline))
        .accessibilityHidden(true)
    }
}
