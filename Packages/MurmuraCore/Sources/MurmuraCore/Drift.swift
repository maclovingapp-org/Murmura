import Foundation

/// Gentle variation: a slow, smooth wander in -1...1 made of three sines with unrelated periods,
/// so a mix never settles into an audible cycle. Each sound gets its own phases and periods.
public struct DriftGenerator: Sendable {
    public let periods: (Double, Double, Double)
    public let phases: (Double, Double, Double)

    /// How far a level moves when drift is on, as a fraction of the level (0.22 ≈ +3.4 / -4.7 dB).
    public static let depth: Float = 0.22

    public init(seed: UInt64) {
        var rng = SplitMix64(seed: seed)
        func r(_ a: Double, _ b: Double) -> Double { a + (b - a) * rng.nextUnit() }
        periods = (r(71, 113), r(37, 53), r(19, 29))
        phases = (r(0, 2 * .pi), r(0, 2 * .pi), r(0, 2 * .pi))
    }

    public static func seed(for id: SoundID) -> UInt64 {
        // FNV-1a: stable across launches (Swift's hashValue is not).
        var h: UInt64 = 0xcbf29ce484222325
        for b in id.rawValue.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return h
    }

    /// The wander at `time` seconds, in -1...1.
    public func value(at time: Double) -> Double {
        let a = sin(2 * .pi * time / periods.0 + phases.0)
        let b = sin(2 * .pi * time / periods.1 + phases.1)
        let c = sin(2 * .pi * time / periods.2 + phases.2)
        return (a + 0.6 * b + 0.4 * c) / 2.0
    }
}

/// A small, fast, seedable generator (public domain algorithm by Sebastiano Vigna).
public struct SplitMix64: Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
    public mutating func nextUnit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
