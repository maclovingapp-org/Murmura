import Foundation
import Synchronization

/// A float the main thread writes and the audio thread reads, without locks.
public final class AtomicFloat: Sendable {
    private let bits: Atomic<UInt32>
    public init(_ value: Float) { bits = Atomic(value.bitPattern) }
    public var value: Float {
        get { Float(bitPattern: bits.load(ordering: .relaxed)) }
        set { bits.store(newValue.bitPattern, ordering: .relaxed) }
    }
    public func store(_ v: Float) { bits.store(v.bitPattern, ordering: .relaxed) }
    public func load() -> Float { Float(bitPattern: bits.load(ordering: .relaxed)) }
}

/// Where the whole mix is heading: playing (1 × volume) or paused (0), and how fast to get there.
/// One per engine, shared by every voice.
public final class MasterControl: Sendable {
    /// Target in 0...1 (play state × volume).
    public let target = AtomicFloat(0)
    /// Change per second while moving toward the target.
    public let slope = AtomicFloat(1)
    /// 1 when drift is on, 0 when off. Voices ease in and out of it over a few seconds.
    public let drift = AtomicFloat(0)
    /// Bumped when the engine stops or restarts, so every voice starts its next render from silence.
    let epoch = Atomic<Int>(0)

    public init() {}

    /// After a stop or a device change: every voice starts again from silence, whatever it last rendered.
    public func resetToSilence() {
        target.store(0)
        epoch.add(1, ordering: .relaxed)
    }

    /// Moves to `value` so the whole change from `from` takes `seconds`.
    public func move(to value: Float, from: Float, over seconds: Double) {
        slope.store(Self.slope(distance: abs(value - from), seconds: seconds))
        target.store(min(1, max(0, value)))
    }

    static func slope(distance: Float, seconds: Double) -> Float {
        guard seconds > 0.0005 else { return 1_000 }
        return max(distance, 0.0001) / Float(seconds)
    }
}

/// One sound's level target and fade length, set by the interface, and what the audio thread last rendered.
/// Level changes are ramped in the power domain, so a crossfade between two sounds keeps the loudness even.
public final class VoiceControl: Sendable {
    public let target = AtomicFloat(0)
    /// How long the move to `target` takes, in seconds.
    public let seconds = AtomicFloat(0.001)
    /// The level the kernel reached at the end of its last render (drift excluded).
    public let renderedLevel = AtomicFloat(0)
    /// The master level the kernel reached at the end of its last render.
    public let renderedMaster = AtomicFloat(0)

    public init() {}

    /// Moves to `value` over `seconds` (from wherever the voice is now; `from` is kept for symmetry with the master).
    public func move(to value: Float, from: Float = 0, over seconds: Double) {
        self.seconds.store(Float(max(0.0005, seconds)))
        target.store(min(1, max(0, value)))
    }

    /// True once the voice has faded all the way out and can be removed.
    public var isSilent: Bool { target.load() == 0 && renderedLevel.load() == 0 }
}

/// Renders one sound: a seamless loop or generated noise, with its level and the master fade applied
/// sample by sample. Real-time safe: no allocation, no locks, no Objective-C, no I/O.
public final class VoiceKernel: @unchecked Sendable {
    public enum Source: Sendable {
        case loop(LoopBuffer)
        case noise(NoiseColor)
    }

    public let control: VoiceControl
    public let master: MasterControl
    public let source: Source
    public let sampleRate: Double

    // Audio-thread state.
    /// The level's gain squared (power), ramped linearly; the level shown and published is its fourth root.
    private var power: Float = 0
    private var seenTarget: Float = -1
    private var seenSeconds: Float = -1
    private var powerStep: Float = 0
    private var masterLevel: Float
    private var epoch: Int
    private var driftMix: Float
    private var position: Int
    private var noiseL: NoiseGenerator
    private var noiseR: NoiseGenerator
    private let drift: DriftGenerator
    private var clock: Double
    private let loop: LoopBuffer?

    /// - Parameters:
    ///   - startMaster: the master level this voice starts from (0 when playback is starting, so it fades in;
    ///     the current master when a sound joins a mix that is already playing).
    public init(id: SoundID, source: Source, control: VoiceControl, master: MasterControl,
                sampleRate: Double, startMaster: Float, startPosition: Int = 0) {
        self.control = control
        self.master = master
        self.source = source
        self.sampleRate = sampleRate
        self.masterLevel = startMaster
        self.epoch = master.epoch.load(ordering: .relaxed)
        self.driftMix = master.drift.load()
        let seed = DriftGenerator.seed(for: id)
        drift = DriftGenerator(seed: seed)
        noiseL = NoiseGenerator(color: .white, seed: UInt32(truncatingIfNeeded: seed))
        noiseR = NoiseGenerator(color: .white, seed: UInt32(truncatingIfNeeded: seed >> 32))
        clock = Double(seed % 997)
        if case let .loop(buffer) = source {
            loop = buffer
            position = buffer.frames > 0 ? startPosition % buffer.frames : 0
        } else {
            loop = nil
            position = 0
        }
        if case let .noise(color) = source {
            noiseL = NoiseGenerator(color: color, seed: UInt32(truncatingIfNeeded: seed) | 1)
            noiseR = NoiseGenerator(color: color, seed: UInt32(truncatingIfNeeded: seed >> 32) | 2)
        }
    }

    /// Fills `frames` samples of each channel. Returns true when the output is silent.
    @discardableResult
    public func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) -> Bool {
        let e = master.epoch.load(ordering: .relaxed)
        if e != epoch { epoch = e; masterLevel = 0 }
        let target = control.target.load()
        let seconds = control.seconds.load()
        let mTarget = master.target.load()
        let sr = Float(sampleRate)
        let targetPower = LevelCurve.gain(target) * LevelCurve.gain(target)
        if target != seenTarget || seconds != seenSeconds {
            seenTarget = target; seenSeconds = seconds
            powerStep = max(abs(targetPower - power), 1e-7) / (max(seconds, 0.0005) * sr)
        }
        let step = powerStep
        let mStep = max(master.slope.load(), 0) / sr
        let driftTarget = master.drift.load()

        if power == 0 && targetPower == 0 || masterLevel == 0 && mTarget == 0 {
            left.update(repeating: 0, count: frames)
            right.update(repeating: 0, count: frames)
            advance(frames)
            publish()
            return true
        }

        // Drift is slow, so it is computed at the ends of the block and interpolated.
        let blockSeconds = Double(frames) / sampleRate
        let driftMixEnd = approach(driftMix, driftTarget, Float(blockSeconds) / 4)
        let d0 = Float(drift.value(at: clock)) * driftMix * DriftGenerator.depth
        let d1 = Float(drift.value(at: clock + blockSeconds)) * driftMixEnd * DriftGenerator.depth
        let dStep = (d1 - d0) / Float(max(frames, 1))
        var d = d0

        if let loop {
            let base = loop.samples
            let count = loop.frames
            var pos = position
            for i in 0..<frames {
                power = approach(power, targetPower, step)
                masterLevel = approach(masterLevel, mTarget, mStep)
                let gain = min(1, power.squareRoot() * (1 + d) * (1 + d)) * LevelCurve.gain(masterLevel) * (1 / 32768.0)
                d += dStep
                let p = base + pos &* 2
                left[i] = Float(p[0]) * gain
                right[i] = Float(p[1]) * gain
                pos &+= 1
                if pos >= count { pos = 0 }
            }
            position = pos
        } else {
            for i in 0..<frames {
                power = approach(power, targetPower, step)
                masterLevel = approach(masterLevel, mTarget, mStep)
                let gain = min(1, power.squareRoot() * (1 + d) * (1 + d)) * LevelCurve.gain(masterLevel)
                d += dStep
                left[i] = noiseL.next() * gain
                right[i] = noiseR.next() * gain
            }
        }
        driftMix = driftMixEnd
        clock += blockSeconds
        publish()
        return false
    }

    @inline(__always)
    private func approach(_ value: Float, _ target: Float, _ step: Float) -> Float {
        if value < target { return min(target, value + step) }
        if value > target { return max(target, value - step) }
        return value
    }

    private func advance(_ frames: Int) {
        clock += Double(frames) / sampleRate
        if let loop, loop.frames > 0 { position = (position + frames) % loop.frames }
    }

    private func publish() {
        control.renderedLevel.store(power.squareRoot().squareRoot())
        control.renderedMaster.store(masterLevel)
    }

    /// Where the loop is now (for tests).
    public var loopPosition: Int { position }
}
