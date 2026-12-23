import Foundation

/// The six groups the mixer shows, top to bottom. The order is the order of a dusk sky:
/// ink at the top, then iris, plum, clay, sand, and moss for the land.
public enum SoundGroup: String, CaseIterable, Codable, Sendable, Identifiable {
    case weather
    case water
    case fireAndNight
    case places
    case machines
    case noise

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .weather: "Weather"
        case .water: "Water"
        case .fireAndNight: "Fire and night"
        case .places: "Places"
        case .machines: "Machines"
        case .noise: "Noise colours"
        }
    }

    /// The colour family of the group's bands (see the app's design system).
    public var hue: BandHue {
        switch self {
        case .weather: .ink
        case .water: .iris
        case .fireAndNight: .plum
        case .places: .clay
        case .machines: .sand
        case .noise: .moss
        }
    }
}

/// The dusk palette, top of the sky to the land.
public enum BandHue: String, CaseIterable, Codable, Sendable {
    case ink, iris, plum, clay, sand, moss
}

public enum NoiseColor: String, CaseIterable, Codable, Sendable {
    case white, pink, brown
}

/// Where a sound's audio comes from.
public enum SoundSource: Hashable, Sendable {
    /// A recorded loop shipped in the app bundle (`Sounds/<resource>.m4a`).
    case recording(resource: String)
    /// Noise generated in code, never stored as a file.
    case noise(NoiseColor)
}

public struct SoundID: RawRepresentable, Hashable, Codable, Sendable, Comparable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }
    public static func < (a: SoundID, b: SoundID) -> Bool { a.rawValue < b.rawValue }

    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }
}

public struct Sound: Identifiable, Hashable, Sendable {
    public let id: SoundID
    public let name: String
    public let group: SoundGroup
    public let source: SoundSource
    /// Position inside its group; alternates the band's tone.
    public let indexInGroup: Int

    public var isGenerated: Bool {
        if case .noise = source { return true }
        return false
    }
}

/// Every sound Murmura has, in display order.
public enum Catalog {
    public static let all: [Sound] = build([
        (.weather, [("rain", "Rain"), ("rainroof", "Rain on a window"), ("thunder", "Distant thunder"), ("wind", "Wind")]),
        (.water, [("waves", "Waves"), ("stream", "Stream")]),
        (.fireAndNight, [("fire", "Fire"), ("night", "Night insects")]),
        (.places, [("cafe", "Café"), ("train", "Train"), ("forest", "Forest")]),
        (.machines, [("fan", "Air conditioner"), ("airplane", "Airplane cabin")]),
    ])

    public static let byID: [SoundID: Sound] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func sound(_ id: SoundID) -> Sound? { byID[id] }

    public static func sounds(in group: SoundGroup) -> [Sound] { all.filter { $0.group == group } }

    /// Groups that have at least one sound, in display order.
    public static var groups: [SoundGroup] { SoundGroup.allCases.filter { g in all.contains { $0.group == g } } }

    private static func build(_ recorded: [(SoundGroup, [(String, String)])]) -> [Sound] {
        var result: [Sound] = []
        for (group, items) in recorded {
            for (i, item) in items.enumerated() {
                result.append(Sound(id: SoundID(rawValue: item.0), name: item.1, group: group,
                                    source: .recording(resource: item.0), indexInGroup: i))
            }
        }
        let noise: [(NoiseColor, String)] = [(.white, "White noise"), (.pink, "Pink noise"), (.brown, "Brown noise")]
        for (i, (color, name)) in noise.enumerated() {
            result.append(Sound(id: SoundID(rawValue: color.rawValue), name: name, group: .noise,
                                source: .noise(color), indexInGroup: i))
        }
        return result
    }
}
