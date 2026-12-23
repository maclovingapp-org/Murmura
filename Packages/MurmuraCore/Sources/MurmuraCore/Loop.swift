import Foundation

/// A prepared, seamless loop: interleaved 16-bit stereo, ready for the voice kernel.
/// The memory is either owned (tests, fresh builds) or a read-only mapping of a cache file.
public final class LoopBuffer: @unchecked Sendable {
    public let frames: Int
    public let sampleRate: Double
    /// Interleaved L, R, L, R…
    public let samples: UnsafePointer<Int16>
    private let release: @Sendable (UnsafeRawPointer) -> Void

    public init(frames: Int, sampleRate: Double, samples: UnsafePointer<Int16>, release: @escaping @Sendable (UnsafeRawPointer) -> Void) {
        self.frames = frames
        self.sampleRate = sampleRate
        self.samples = samples
        self.release = release
    }

    /// Copies interleaved stereo samples into owned memory.
    public convenience init(interleaved: [Int16], sampleRate: Double) {
        let count = interleaved.count
        let p = UnsafeMutablePointer<Int16>.allocate(capacity: max(count, 2))
        p.initialize(repeating: 0, count: max(count, 2))
        interleaved.withUnsafeBufferPointer { src in
            if let base = src.baseAddress { p.update(from: base, count: count) }
        }
        self.init(frames: count / 2, sampleRate: sampleRate, samples: UnsafePointer(p)) { raw in
            UnsafeMutableRawPointer(mutating: raw).deallocate()
        }
    }

    deinit { release(UnsafeRawPointer(samples)) }

    public var byteCount: Int { frames * 2 * MemoryLayout<Int16>.size }

    public func sample(frame: Int, channel: Int) -> Int16 { samples[frame * 2 + channel] }
}

/// Turns a recording with an overlap tail into a seamless loop.
///
/// The source holds `loop + overlap` frames. The last `overlap` frames are crossfaded into the first `overlap`
/// frames, so frame `loop - 1` is followed by what originally came after it. The seam is therefore continuous
/// by construction, with no click and no gap, whatever the codec did at the file's edges.
public enum LoopBuilder {
    public enum Failure: Error, Equatable {
        case tooShort(frames: Int, overlap: Int)
        case channelMismatch
    }

    /// - Parameters:
    ///   - channels: one or two arrays of float samples (-1...1) of equal length. Mono is copied to both sides.
    ///   - overlap: crossfade length in frames.
    ///   - gain: linear gain applied while converting (loudness matching).
    public static func build(channels: [[Float]], overlap: Int, gain: Float = 1, sampleRate: Double) throws -> LoopBuffer {
        guard let first = channels.first, channels.count <= 2, channels.allSatisfy({ $0.count == first.count }) else {
            throw Failure.channelMismatch
        }
        let total = first.count
        let loop = total - overlap
        guard overlap > 0, loop >= overlap * 2 else { throw Failure.tooShort(frames: total, overlap: overlap) }
        let stereo = channels.count > 1 ? channels : [channels[0], channels[0]]
        let head = stereo.map { Array($0[0..<overlap]) }
        let tail = stereo.map { Array($0[loop..<loop + overlap]) }
        var out = crossfadedHead(head: head, tail: tail, gain: gain)
        out.reserveCapacity(loop * 2)
        out += interleave(stereo.map { $0[overlap..<loop] }, gain: gain)
        return LoopBuffer(interleaved: out, sampleRate: sampleRate)
    }

    /// The loop's first `overlap` frames: its own start crossfaded with what follows the loop point. Used by `build`
    /// and by the app's streaming preparation, so both give the same samples.
    public static func crossfadedHead(head: [[Float]], tail: [[Float]], gain: Float) -> [Int16] {
        let overlap = head[0].count
        let law = crossfadeLaw(head: head, tail: tail)
        var out = [Int16](repeating: 0, count: overlap * 2)
        for i in 0..<overlap {
            let t = (Float(i) + 0.5) / Float(overlap)
            let (gIn, gOut) = law.gains(t)
            for c in 0..<2 {
                let hc = head[min(c, head.count - 1)], tc = tail[min(c, tail.count - 1)]
                out[i * 2 + c] = quantize((hc[i] * gIn + tc[i] * gOut) * gain)
            }
        }
        return out
    }

    /// Interleaves one or two channels to 16-bit stereo with `gain` (mono is copied to both sides).
    public static func interleave<C: RandomAccessCollection>(_ channels: [C], gain: Float) -> [Int16] where C.Element == Float, C.Index == Int {
        guard let left = channels.first else { return [] }
        let right = channels.count > 1 ? channels[1] : left
        var out = [Int16](repeating: 0, count: left.count * 2)
        var i = 0
        for (l, r) in zip(left, right) {
            out[i] = quantize(l * gain); out[i + 1] = quantize(r * gain)
            i += 2
        }
        return out
    }

    static func crossfadeLaw(head: [[Float]], tail: [[Float]]) -> Law {
        let l = head.count > 1 ? 1 : 0
        let overlap = head[0].count
        return crossfadeLaw(left: head[0] + tail[0], right: head[l] + tail[min(l, tail.count - 1)], loop: overlap, overlap: overlap)
    }

    public enum Law: Equatable, Sendable {
        /// For uncorrelated material (rain, wind, crowds): keeps the power constant.
        case equalPower
        /// For correlated material (a steady hum): keeps the amplitude constant.
        case equalGain

        func gains(_ t: Float) -> (Float, Float) {
            switch self {
            case .equalPower: (sin(t * .pi / 2), cos(t * .pi / 2))
            case .equalGain: (t, 1 - t)
            }
        }
    }

    /// Picks the crossfade law from how alike the head and the tail are.
    static func crossfadeLaw(left: [Float], right: [Float], loop: Int, overlap: Int) -> Law {
        var dot: Double = 0, a2: Double = 0, b2: Double = 0
        let step = max(1, overlap / 4096)
        var i = 0
        while i < overlap {
            let a = Double(left[i] + right[i]), b = Double(left[loop + i] + right[loop + i])
            dot += a * b; a2 += a * a; b2 += b * b
            i += step
        }
        let r = (a2 > 0 && b2 > 0) ? dot / (a2.squareRoot() * b2.squareRoot()) : 0
        return r > 0.5 ? .equalGain : .equalPower
    }

    @inline(__always)
    static func quantize(_ x: Float) -> Int16 {
        let v = (x * 32767).rounded()
        return Int16(min(32767, max(-32768, v)))
    }
}

/// Measures how a loop's seam compares with the rest of it, for tests and the Debug loop check.
public enum SeamMetrics {
    public struct Report: Sendable {
        /// Largest sample-to-sample step across the seam (last frame → first frame), either channel.
        public let seamStep: Double
        /// The 99.9th percentile of sample-to-sample steps inside the loop.
        public let typicalStep: Double
        /// Short-term RMS just before and just after the seam, and the loop's median short-term RMS.
        public let rmsBefore: Double
        public let rmsAfter: Double
        public let medianRMS: Double
        /// The 99th percentile of loudness changes between neighbouring 50 ms windows inside the loop (dB).
        public let typicalJumpDB: Double

        /// True when the seam's step is no bigger than steps the recording makes anyway.
        public var isSeamless: Bool { seamStep <= max(typicalStep * 1.05, 64) }
        /// True when the loudness change across the seam is no bigger than the recording's own changes.
        public var isEvenAcrossSeam: Bool { loudnessJumpDB <= max(3, typicalJumpDB) }
        /// Loudness jump at the seam in dB (positive either way).
        public var loudnessJumpDB: Double {
            guard rmsBefore > 0, rmsAfter > 0 else { return 0 }
            return abs(20 * log10(rmsAfter / rmsBefore))
        }
    }

    public static func analyze(_ loop: LoopBuffer) -> Report {
        let n = loop.frames
        let s = loop.samples
        var steps: [Double] = []
        steps.reserveCapacity(n / 4)
        var i = 1
        while i < n {
            for c in 0..<2 {
                steps.append(abs(Double(s[i * 2 + c]) - Double(s[(i - 1) * 2 + c])))
            }
            i += 3
        }
        steps.sort()
        let typical = steps.isEmpty ? 0 : steps[min(steps.count - 1, Int(Double(steps.count) * 0.999))]
        var seam: Double = 0
        for c in 0..<2 {
            seam = max(seam, abs(Double(s[c]) - Double(s[(n - 1) * 2 + c])))
        }
        let window = Int(loop.sampleRate * 0.05)
        func rms(from start: Int, count: Int) -> Double {
            var acc: Double = 0
            for k in 0..<count {
                let f = (start + k + n) % n
                let a = Double(s[f * 2]), b = Double(s[f * 2 + 1])
                acc += a * a + b * b
            }
            return (acc / Double(count * 2)).squareRoot()
        }
        var windows: [Double] = []
        var w = 0
        while w + window <= n {
            windows.append(rms(from: w, count: window))
            w += window
        }
        var jumps: [Double] = []
        for k in 1..<max(windows.count, 1) where windows[k] > 0 && windows[k - 1] > 0 {
            jumps.append(abs(20 * log10(windows[k] / windows[k - 1])))
        }
        jumps.sort()
        let typicalJump = jumps.isEmpty ? 0 : jumps[min(jumps.count - 1, Int(Double(jumps.count) * 0.99))]
        windows.sort()
        let median = windows.isEmpty ? 0 : windows[windows.count / 2]
        return Report(seamStep: seam, typicalStep: typical,
                      rmsBefore: rms(from: n - window, count: window),
                      rmsAfter: rms(from: 0, count: window),
                      medianRMS: median, typicalJumpDB: typicalJump)
    }
}
