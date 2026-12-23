import Foundation

/// A named set of levels, one per sound (0 = off, 1 = full). Sounds not listed are off.
public struct Mix: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case builtIn, user }

    public var id: String
    public var name: String
    public var kind: Kind
    /// Sound ID → level in 0...1. Levels for sounds this version doesn't know are kept, not dropped.
    public var levels: [String: Double]

    public init(id: String = UUID().uuidString, name: String, kind: Kind = .user, levels: [String: Double]) {
        self.id = id
        self.name = name
        self.kind = kind
        self.levels = levels.filter { $0.value > 0 }.mapValues { Mix.clamp($0) }
    }

    public func level(_ sound: SoundID) -> Double { levels[sound.rawValue] ?? 0 }

    public mutating func setLevel(_ value: Double, for sound: SoundID) {
        let v = Mix.clamp(value)
        if v <= 0 { levels[sound.rawValue] = nil } else { levels[sound.rawValue] = v }
    }

    /// The sounds this mix plays, in catalogue order (only sounds this version knows).
    public var activeSounds: [Sound] { Catalog.all.filter { level($0.id) > 0 } }

    public var isSilent: Bool { activeSounds.isEmpty }

    public static func clamp(_ v: Double) -> Double {
        guard v.isFinite else { return 0 }
        return min(1, max(0, (v * 1000).rounded() / 1000))
    }
}

/// The six mixes Murmura ships with. Their levels can be changed (the change is remembered) and restored.
public enum BuiltInMixes {
    public static let all: [Mix] = [
        Mix(id: "builtin.rainy-study", name: "Rainy study", kind: .builtIn,
            levels: ["rain": 0.55, "rainroof": 0.32, "brown": 0.2]),
        Mix(id: "builtin.night-train", name: "Night train", kind: .builtIn,
            levels: ["train": 0.62, "rain": 0.3]),
        Mix(id: "builtin.shoreline", name: "Shoreline", kind: .builtIn,
            levels: ["waves": 0.62, "wind": 0.24]),
        Mix(id: "builtin.hearth", name: "Hearth", kind: .builtIn,
            levels: ["fire": 0.6, "wind": 0.2, "rainroof": 0.22]),
        Mix(id: "builtin.corner-cafe", name: "Corner café", kind: .builtIn,
            levels: ["cafe": 0.55, "rain": 0.22]),
        Mix(id: "builtin.deep-focus", name: "Deep focus", kind: .builtIn,
            levels: ["brown": 0.5, "pink": 0.14, "fan": 0.3]),
    ]

    public static let byID: [String: Mix] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}
