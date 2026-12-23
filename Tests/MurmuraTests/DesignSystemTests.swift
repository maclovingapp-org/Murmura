import Foundation
import MurmuraCore
import Testing
@testable import Murmura

/// The contrast table in docs/design-system.md, checked against the real tokens.
@Suite struct DesignSystemTests {
    static func luminance(_ hex: UInt32) -> Double {
        func ch(_ s: UInt32) -> Double {
            let c = Double((hex >> s) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * ch(16) + 0.7152 * ch(8) + 0.0722 * ch(0)
    }

    static func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    nonisolated static let palettes: [(String, Palette)] = [("dawn", .dawn), ("dusk", .dusk),
                                                ("dawn, increased contrast", .dawnHighContrast),
                                                ("dusk, increased contrast", .duskHighContrast)]

    @Test(arguments: palettes.map(\.0))
    func textReachesAAOnEverySurface(_ name: String) {
        let p = Self.palettes.first { $0.0 == name }!.1
        for surface in [p.sky, p.surface, p.raised, p.field] {
            #expect(Self.ratio(p.text, surface) >= 4.5)
            #expect(Self.ratio(p.text2, surface) >= 4.5, "secondary text on \(String(surface, radix: 16))")
            #expect(Self.ratio(p.warning, surface) >= 4.5, "warning text")
        }
        #expect(Self.ratio(p.onSun, p.sun) >= 4.5, "text on the play button and primary pills")
    }

    @Test(arguments: palettes.map(\.0))
    func bandTextAndLevelMarkersReadOnEveryTone(_ name: String) {
        let p = Self.palettes.first { $0.0 == name }!.1
        for hue in BandHue.allCases {
            for tone in 0..<2 {
                let fill = p.fill(hue, tone: tone), track = p.track(hue, tone: tone)
                #expect(Self.ratio(p.text, fill) >= 4.5, "\(hue) fill text")
                #expect(Self.ratio(p.text, track) >= 4.5, "\(hue) track text")
                #expect(Self.ratio(p.horizon, fill) >= 3, "\(hue) level marker on fill")
                #expect(Self.ratio(p.horizon, track) >= 3, "\(hue) level marker on track")
                #expect(Self.ratio(p.focus, fill) >= 3, "\(hue) focus ring on fill")
            }
        }
    }

    @Test(arguments: palettes.map(\.0))
    func controlsReachThreeToOne(_ name: String) {
        let p = Self.palettes.first { $0.0 == name }!.1
        for surface in [p.sky, p.surface, p.raised] {
            #expect(Self.ratio(p.focus, surface) >= 3, "focus ring")
            #expect(Self.ratio(p.sun, surface) >= 3, "play button and switches")
            #expect(Self.ratio(p.text2, p.field) >= 3, "switch outline when off")
        }
    }

    @Test func everySoundHasItsGroupsColour() {
        for sound in Catalog.all {
            #expect(Palette.dusk.bands[sound.group.hue] != nil)
        }
    }
}
