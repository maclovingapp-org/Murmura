import Foundation

/// How a 0...1 level becomes a gain. Squared, so the lower half of a band is usable for quiet background.
public enum LevelCurve {
    @inline(__always)
    public static func gain(_ level: Float) -> Float {
        let l = min(1, max(0, level))
        return l * l
    }

    /// Percent as shown in the interface and spoken by VoiceOver.
    public static func percent(_ level: Double) -> Int { Int((min(1, max(0, level)) * 100).rounded()) }
}

/// Fade lengths, in seconds. Starting playback never jumps to full volume.
public enum Fades {
    public static let start: Double = 2.5
    public static let stop: Double = 2.0
    public static let mixChange: Double = 3.0
    /// Smoothing for a level drag or a volume change (avoids zipper noise).
    public static let adjust: Double = 0.08
    /// Fade used when the Mac goes to sleep or the microphone becomes busy.
    public static let quick: Double = 0.6
}
