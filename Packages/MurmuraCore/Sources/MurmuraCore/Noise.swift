import Foundation

/// White, pink and brown noise generated sample by sample. Real-time safe: no allocation, no locks.
/// Each colour is scaled to about the same loudness (RMS near -17 dBFS) so switching between them is even.
public struct NoiseGenerator: Sendable {
    public let color: NoiseColor
    private var rng: UInt32
    // Pink: Paul Kellett's refined filter (public domain, music-dsp archive).
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0, b3: Float = 0, b4: Float = 0, b5: Float = 0, b6: Float = 0
    // Brown: leaky integrator.
    private var brown: Float = 0

    public init(color: NoiseColor, seed: UInt32) {
        self.color = color
        rng = seed == 0 ? 0x9E3779B9 : seed
    }

    @inline(__always)
    private mutating func white() -> Float {
        // xorshift32
        rng ^= rng << 13
        rng ^= rng >> 17
        rng ^= rng << 5
        return Float(Int32(bitPattern: rng)) * (1.0 / 2147483648.0)
    }

    @inline(__always)
    public mutating func next() -> Float {
        let w = white()
        switch color {
        case .white:
            return w * 0.245
        case .pink:
            b0 = 0.99886 * b0 + w * 0.0555179
            b1 = 0.99332 * b1 + w * 0.0750759
            b2 = 0.96900 * b2 + w * 0.1538520
            b3 = 0.86650 * b3 + w * 0.3104856
            b4 = 0.55000 * b4 + w * 0.5329522
            b5 = -0.7616 * b5 - w * 0.0168980
            let p = b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362
            b6 = w * 0.115926
            return p * 0.0806
        case .brown:
            brown = (brown + 0.02 * w) / 1.02
            return brown * 2.45
        }
    }
}
