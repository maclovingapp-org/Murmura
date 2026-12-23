import AppKit
import MurmuraCore
import SwiftUI

// Murmura's design tokens. Views use these roles, never literal colours, sizes or fonts.
// The look and the reasoning are in docs/design-system.md; the contrast table there is checked by
// MurmuraTests/DesignSystemTests.

// MARK: - Colour

/// One appearance's colours. `dusk` is Dark Mode, `dawn` is Light Mode.
nonisolated struct Palette: Sendable {
    let sky: UInt32          // window background
    let surface: UInt32      // sidebar, bars
    let raised: UInt32       // popovers, menus, the selected mix
    let field: UInt32        // text fields, rails
    let text: UInt32
    let text2: UInt32        // secondary text
    let hairline: UInt32     // dividers (decorative)
    let focus: UInt32        // keyboard focus ring
    let sun: UInt32          // the play button, primary buttons, switches when on
    let onSun: UInt32        // text and glyphs on `sun`
    let horizon: UInt32      // the level marker at the end of each band's fill
    let warning: UInt32      // text of notices that need attention
    let bands: [BandHue: (UInt32, UInt32)]   // fill colours, two tones per hue
    let trackMix: Double     // how far a band's unlit track is mixed toward the sky

    static let dusk = Palette(
        sky: 0x141622, surface: 0x1A1D2B, raised: 0x232738, field: 0x0F111A,
        text: 0xF2E9DA, text2: 0xB8B1C2, hairline: 0x2C3043, focus: 0xF0C67E,
        sun: 0xEBC488, onSun: 0x1A1C28, horizon: 0xF2E9DA, warning: 0xF0B08A,
        bands: [.ink: (0x3A4766, 0x323E5B), .iris: (0x4A4473, 0x423C69), .plum: (0x643A5D, 0x5A3353),
                .clay: (0x86452F, 0x7A3E2A), .sand: (0x755A32, 0x6A512C), .moss: (0x45603A, 0x3D5534)],
        trackMix: 0.62)

    static let dawn = Palette(
        sky: 0xF6F0E6, surface: 0xEEE6DA, raised: 0xFCF9F4, field: 0xFFFFFF,
        text: 0x1C1F2E, text2: 0x535870, hairline: 0xDCD2C3, focus: 0x3E4FA6,
        sun: 0x2A2E45, onSun: 0xF6F0E6, horizon: 0x1C1F2E, warning: 0x8E3A1E,
        bands: [.ink: (0xA8B6D2, 0xB6C2DA), .iris: (0xB8B0DD, 0xC5BEE4), .plum: (0xD9AACC, 0xE2B9D5),
                .clay: (0xEAAE93, 0xEFBDA5), .sand: (0xE9CB97, 0xEFD6AB), .moss: (0xB3C79A, 0xC1D3AA)],
        trackMix: 0.62)

    /// Increase Contrast: stronger dividers, secondary text as strong as primary, tracks further from fills.
    static let duskHighContrast = Palette(
        sky: 0x0E1018, surface: 0x141724, raised: 0x1E2233, field: 0x07080D,
        text: 0xFFF8EC, text2: 0xE6DFEE, hairline: 0x7A7F99, focus: 0xFFD27F,
        sun: 0xF5CF92, onSun: 0x10121B, horizon: 0xFFF8EC, warning: 0xFFC2A0,
        bands: dusk.bands, trackMix: 0.8)

    static let dawnHighContrast = Palette(
        sky: 0xFAF6EF, surface: 0xF2EBE0, raised: 0xFFFFFF, field: 0xFFFFFF,
        text: 0x0B0D16, text2: 0x2B2F44, hairline: 0x8A8170, focus: 0x26338A,
        sun: 0x14172A, onSun: 0xFFFFFF, horizon: 0x0B0D16, warning: 0x6E2A12,
        bands: dawn.bands, trackMix: 0.8)

    func fill(_ hue: BandHue, tone: Int) -> UInt32 {
        let pair = bands[hue] ?? (0x808080, 0x808080)
        return tone % 2 == 0 ? pair.0 : pair.1
    }

    func track(_ hue: BandHue, tone: Int) -> UInt32 { Self.mix(fill(hue, tone: tone), sky, trackMix) }

    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func ch(_ v: UInt32, _ s: UInt32) -> Double { Double((v >> s) & 0xFF) }
        func m(_ s: UInt32) -> UInt32 { UInt32((ch(a, s) * (1 - t) + ch(b, s) * t).rounded()) << s }
        return m(16) | m(8) | m(0)
    }
}

nonisolated enum PaletteChoice {
    static func palette(for appearance: NSAppearance) -> Palette {
        switch appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]) {
        case .darkAqua?: .dusk
        case .accessibilityHighContrastDarkAqua?: .duskHighContrast
        case .accessibilityHighContrastAqua?: .dawnHighContrast
        default: .dawn
        }
    }
}

nonisolated extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    /// A colour that follows Light, Dark and Increase Contrast.
    static func murmura(_ pick: @escaping @Sendable (Palette) -> UInt32) -> NSColor {
        NSColor(name: nil) { appearance in NSColor(hex: pick(PaletteChoice.palette(for: appearance))) }
    }
}

/// Colour roles for views.
enum Ink {
    static let sky = Color(nsColor: .murmura(\.sky))
    static let surface = Color(nsColor: .murmura(\.surface))
    static let raised = Color(nsColor: .murmura(\.raised))
    static let field = Color(nsColor: .murmura(\.field))
    static let text = Color(nsColor: .murmura(\.text))
    static let text2 = Color(nsColor: .murmura(\.text2))
    static let hairline = Color(nsColor: .murmura(\.hairline))
    static let focus = Color(nsColor: .murmura(\.focus))
    static let sun = Color(nsColor: .murmura(\.sun))
    static let onSun = Color(nsColor: .murmura(\.onSun))
    static let horizon = Color(nsColor: .murmura(\.horizon))
    static let warning = Color(nsColor: .murmura(\.warning))

    static func fill(_ hue: BandHue, tone: Int) -> Color { Color(nsColor: .murmura { $0.fill(hue, tone: tone) }) }
    static func track(_ hue: BandHue, tone: Int) -> Color { Color(nsColor: .murmura { $0.track(hue, tone: tone) }) }

    static func fill(for sound: Sound) -> Color { fill(sound.group.hue, tone: sound.indexInGroup) }
    static func track(for sound: Sound) -> Color { track(sound.group.hue, tone: sound.indexInGroup) }
}

// MARK: - Type

/// The two bundled typefaces (SIL Open Font License): Literata for sound and mix names, Karla for everything else.
nonisolated enum TypeRole: CaseIterable {
    case caption        // Karla 11: notes, group labels
    case label          // Karla 12 medium: buttons, values
    case body           // Karla 13
    case emphasis       // Karla 13 semibold
    case heading        // Karla 15 semibold: settings sections
    case timer          // Karla 15 medium, tabular figures
    case bandName       // Literata 15 medium
    case mixName        // Literata 14
    case mixNameStrong  // Literata 14 semibold (selected)
    case title          // Literata 26 medium: the current mix
    case panelTitle     // Literata 18 medium: the menu bar panel
    case onboardingTitle // Literata 28 medium

    var family: String {
        switch self {
        case .bandName, .mixName, .mixNameStrong, .title, .panelTitle, .onboardingTitle: "Literata"
        default: "Karla"
        }
    }

    var size: CGFloat {
        switch self {
        case .caption: 11
        case .label: 12
        case .body, .emphasis: 13
        case .heading, .timer, .bandName: 15
        case .mixName, .mixNameStrong: 14
        case .title: 26
        case .panelTitle: 18
        case .onboardingTitle: 28
        }
    }

    var weight: CGFloat {
        switch self {
        case .caption, .body, .mixName: 400
        case .label, .timer, .bandName, .title, .panelTitle, .onboardingTitle: 500
        case .emphasis, .heading, .mixNameStrong: 600
        }
    }
}

/// The person's text size (Settings › Text size). macOS has no system-wide Dynamic Type for custom fonts.
nonisolated enum TextSize: String, CaseIterable, Identifiable {
    case standard, large, larger
    var id: String { rawValue }
    var scale: CGFloat {
        switch self {
        case .standard: 1
        case .large: 1.15
        case .larger: 1.3
        }
    }
    var title: String {
        switch self {
        case .standard: "Standard"
        case .large: "Large"
        case .larger: "Larger"
        }
    }
}

nonisolated private struct TypeScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
nonisolated extension EnvironmentValues {
    var typeScale: CGFloat {
        get { self[TypeScaleKey.self] }
        set { self[TypeScaleKey.self] = newValue }
    }
}

enum Typeface {
    @MainActor private static var cache: [String: NSFont] = [:]

    /// A weight on the variable font's axis, with optical size following the point size.
    @MainActor static func nsFont(family: String, size: CGFloat, weight: CGFloat) -> NSFont {
        let key = "\(family)-\(size)-\(weight)"
        if let f = cache[key] { return f }
        let wght: NSNumber = 0x7767_6874 // 'wght'
        let opsz: NSNumber = 0x6F70_737A // 'opsz'
        var variation: [NSNumber: NSNumber] = [wght: NSNumber(value: Double(weight))]
        if family == "Literata" { variation[opsz] = NSNumber(value: Double(min(72, max(7, size)))) }
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: family,
            NSFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): variation,
            .featureSettings: [[NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                                NSFontDescriptor.FeatureKey.selectorIdentifier: kProportionalNumbersSelector]],
        ])
        let font = NSFont(descriptor: descriptor, size: size) ?? .systemFont(ofSize: size)
        cache[key] = font
        return font
    }

    @MainActor static func font(_ role: TypeRole, scale: CGFloat = 1) -> Font {
        Font(nsFont(family: role.family, size: (role.size * scale).rounded(), weight: role.weight))
    }
}

private struct TypeRoleModifier: ViewModifier {
    let role: TypeRole
    @Environment(\.typeScale) private var scale
    func body(content: Content) -> some View {
        content.font(Typeface.font(role, scale: scale))
    }
}

extension View {
    /// Sets one of Murmura's type roles, scaled by the person's text size.
    func type(_ role: TypeRole) -> some View { modifier(TypeRoleModifier(role: role)) }
}

// MARK: - Space, shape, motion

enum Space {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum Metrics {
    static let bandHeight: CGFloat = 36
    static let bandGap: CGFloat = 3
    static let groupGap: CGFloat = 12
    static let groupGutter: CGFloat = 104
    static let sidebarWidth: CGFloat = 224
    static let horizonLine: CGFloat = 3
    static let swatchSize = CGSize(width: 40, height: 26)
    static let playButton: CGFloat = 44
    static let control: CGFloat = 28     // height of pills, fields, segmented controls
    static let rail: CGFloat = 3
    static let focusRing: CGFloat = 2
    static let minWindow = CGSize(width: 760, height: 520)
    static let defaultWindow = CGSize(width: 900, height: 880)
    static let panelWidth: CGFloat = 320
}

enum Radius {
    static let band: CGFloat = 5
    static let swatch: CGFloat = 5
    static let control: CGFloat = 14  // pills: half the control height
    static let card: CGFloat = 12
    static let row: CGFloat = 8
}

enum Motion {
    /// Level changes in the interface follow the sound: quick, never bouncy.
    static let level = Animation.easeOut(duration: 0.12)
    static let select = Animation.easeInOut(duration: 0.2)
    /// Mix changes take as long on screen as they do in your ears.
    static let mixChange = Animation.easeInOut(duration: Fades.mixChange)

    static func respecting(_ reduceMotion: Bool, _ animation: Animation) -> Animation? {
        reduceMotion ? nil : animation
    }
}
