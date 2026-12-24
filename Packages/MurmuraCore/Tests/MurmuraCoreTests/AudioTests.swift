import Foundation
import Testing
@testable import MurmuraCore

private func rmsDB(_ x: [Float]) -> Double {
    let acc = x.reduce(0.0) { $0 + Double($1) * Double($1) }
    return 10 * log10(acc / Double(x.count))
}

/// Power in a band, by direct DFT over a few bins (slow but exact enough for a test).
private func bandPower(_ x: [Float], sampleRate: Double, from f0: Double, to f1: Double, bins: Int = 24) -> Double {
    let n = x.count
    var total = 0.0
    for k in 0..<bins {
        let f = f0 * pow(f1 / f0, (Double(k) + 0.5) / Double(bins))
        let w = 2 * Double.pi * f / sampleRate
        var re = 0.0, im = 0.0
        for i in 0..<n {
            let hann = 0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(n - 1))
            re += Double(x[i]) * hann * cos(w * Double(i))
            im -= Double(x[i]) * hann * sin(w * Double(i))
        }
        total += (re * re + im * im)
    }
    return total / Double(bins)
}

@Suite struct NoiseTests {
    func samples(_ color: NoiseColor, count: Int, seed: UInt32 = 7) -> [Float] {
        var g = NoiseGenerator(color: color, seed: seed)
        return (0..<count).map { _ in g.next() }
    }

    @Test(arguments: NoiseColor.allCases)
    func everyColourHasTheSameLoudness(_ color: NoiseColor) {
        let level = rmsDB(samples(color, count: 44_100 * 20))
        print("noise \(color): \(level) dBFS")
        #expect(abs(level - -17) < 1.5, "\(color): \(level) dBFS")
    }

    @Test(arguments: NoiseColor.allCases)
    func neverClips(_ color: NoiseColor) {
        let peak = samples(color, count: 44_100 * 30).map(abs).max() ?? 0
        #expect(peak < 0.98, "\(color) peak \(peak)")
    }

    @Test func coloursHaveTheirSlopes() {
        let n = 8192
        func slope(_ color: NoiseColor) -> Double {
            let x = samples(color, count: n, seed: 3)
            let low = bandPower(x, sampleRate: 44_100, from: 200, to: 400)
            let high = bandPower(x, sampleRate: 44_100, from: 3200, to: 6400)
            return 10 * log10(high / low) / 4 // dB per octave over four octaves
        }
        #expect(abs(slope(.white)) < 1.5)
        #expect(abs(slope(.pink) - -3) < 1.5)
        #expect(abs(slope(.brown) - -6) < 1.5)
    }

    @Test func brownNoiseDoesNotWanderOff() {
        let x = samples(.brown, count: 44_100 * 60)
        let mean = x.reduce(0.0) { $0 + Double($1) } / Double(x.count)
        #expect(abs(mean) < 0.02)
    }
}

@Suite struct DriftTests {
    @Test func staysInRangeAndMovesSlowly() {
        let d = DriftGenerator(seed: DriftGenerator.seed(for: "rain"))
        var previous = d.value(at: 0)
        var lowest = 1.0, highest = -1.0, maxStep = 0.0
        for i in 1...36_000 { // one hour at 10 Hz
            let v = d.value(at: Double(i) / 10)
            maxStep = max(maxStep, abs(v - previous))
            lowest = min(lowest, v); highest = max(highest, v)
            previous = v
        }
        #expect(lowest >= -1 && highest <= 1)
        #expect(maxStep < 0.02, "at most 0.2 of its range per second (\(maxStep) per 100 ms)")
        #expect(highest - lowest > 1, "it actually wanders")
    }

    @Test func eachSoundWandersDifferentlyButReproducibly() {
        #expect(DriftGenerator.seed(for: "rain") == DriftGenerator.seed(for: "rain"))
        let a = DriftGenerator(seed: DriftGenerator.seed(for: "rain"))
        let b = DriftGenerator(seed: DriftGenerator.seed(for: "wind"))
        #expect(a.value(at: 100) != b.value(at: 100))
    }
}

@Suite struct LoopBuilderTests {
    /// Noise with a deliberate level change, so a naive cut would jump.
    func swell(frames: Int) -> [[Float]] {
        var g = NoiseGenerator(color: .pink, seed: 11)
        var h = NoiseGenerator(color: .pink, seed: 12)
        return [(0..<frames).map { i in g.next() * (0.6 + 0.4 * Float(i) / Float(frames)) * 3 },
                (0..<frames).map { i in h.next() * (0.6 + 0.4 * Float(i) / Float(frames)) * 3 }]
    }

    @Test func crossfadedLoopHasNoSeam() throws {
        let sr = 44_100.0
        let source = swell(frames: Int(sr * 12))
        let loop = try LoopBuilder.build(channels: source, overlap: Int(sr * 2), sampleRate: sr)
        #expect(loop.frames == Int(sr * 10))
        let report = SeamMetrics.analyze(loop)
        #expect(report.isSeamless, "seam step \(report.seamStep) vs typical \(report.typicalStep)")
        #expect(report.loudnessJumpDB < 1.5)
    }

    @Test func aPlainCutWouldHaveAudibleSeamThatTheMetricCatches() {
        // A sine cut at an arbitrary point: the metric must flag it, or the test above proves nothing.
        let sr = 44_100.0
        let frames = 44_100
        var s = [Int16](repeating: 0, count: frames * 2)
        for i in 0..<frames {
            let v = Int16(12_000 * sin(2 * Double.pi * 441.7 * Double(i) / sr))
            s[i * 2] = v; s[i * 2 + 1] = v
        }
        let report = SeamMetrics.analyze(LoopBuffer(interleaved: s, sampleRate: sr))
        #expect(!report.isSeamless)
    }

    @Test func steadyToneUsesEqualGainAndStaysContinuous() throws {
        let sr = 44_100.0
        let frames = Int(sr * 6)
        let tone = (0..<frames).map { Float(0.3 * sin(2 * Double.pi * 120 * Double($0) / sr)) }
        let law = LoopBuilder.crossfadeLaw(left: tone, right: tone, loop: frames - 22_050, overlap: 22_050)
        #expect(law == .equalGain)
        let loop = try LoopBuilder.build(channels: [tone], overlap: 22_050, sampleRate: sr)
        #expect(SeamMetrics.analyze(loop).isSeamless)
        var noise = NoiseGenerator(color: .white, seed: 5)
        let n = (0..<frames).map { _ in noise.next() }
        var noise2 = NoiseGenerator(color: .white, seed: 6)
        let n2 = (0..<frames).map { _ in noise2.next() }
        #expect(LoopBuilder.crossfadeLaw(left: n, right: n2, loop: frames - 22_050, overlap: 22_050) == .equalPower)
    }

    @Test func streamedPreparationMatchesTheWholeBuild() throws {
        // The app prepares loops in chunks (head, middle, crossfaded head); it must equal the one-piece build.
        let sr = 44_100.0
        let source = swell(frames: Int(sr * 6))
        let overlap = Int(sr), loopFrames = source[0].count - overlap
        let whole = try LoopBuilder.build(channels: source, overlap: overlap, gain: 0.8, sampleRate: sr)
        var streamed = LoopBuilder.crossfadedHead(head: source.map { Array($0[0..<overlap]) },
                                                  tail: source.map { Array($0[loopFrames..<loopFrames + overlap]) }, gain: 0.8)
        var pos = overlap
        while pos < loopFrames {
            let n = min(10_000, loopFrames - pos)
            streamed += LoopBuilder.interleave(source.map { Array($0[pos..<pos + n]) }, gain: 0.8)
            pos += n
        }
        #expect(streamed.count == whole.frames * 2)
        #expect(streamed.indices.allSatisfy { streamed[$0] == whole.samples[$0] })
    }

    @Test func refusesSourcesThatAreTooShort() {
        #expect(throws: LoopBuilder.Failure.tooShort(frames: 100, overlap: 60)) {
            try LoopBuilder.build(channels: [[Float](repeating: 0, count: 100)], overlap: 60, sampleRate: 44_100)
        }
        #expect(throws: LoopBuilder.Failure.channelMismatch) {
            try LoopBuilder.build(channels: [[0, 0], [0]], overlap: 1, sampleRate: 44_100)
        }
    }
}

@Suite struct VoiceKernelTests {
    let sr = 44_100.0

    func render(_ kernel: VoiceKernel, seconds: Double, block: Int = 512) -> [Float] {
        var out: [Float] = []
        let total = Int(seconds * sr)
        var l = [Float](repeating: 0, count: block), r = [Float](repeating: 0, count: block)
        var done = 0
        while done < total {
            let n = min(block, total - done)
            l.withUnsafeMutableBufferPointer { lp in
                r.withUnsafeMutableBufferPointer { rp in
                    _ = kernel.render(frames: n, left: lp.baseAddress!, right: rp.baseAddress!)
                }
            }
            out.append(contentsOf: l[0..<n])
            done += n
        }
        return out
    }

    func constantLoop(_ value: Int16 = 16_384, frames: Int = 44_100) -> LoopBuffer {
        LoopBuffer(interleaved: [Int16](repeating: value, count: frames * 2), sampleRate: 44_100)
    }

    @Test func startingPlaybackFadesInAndNeverJumps() {
        let master = MasterControl()
        let control = VoiceControl()
        control.move(to: 1, over: 0)
        let kernel = VoiceKernel(id: "rain", source: .loop(constantLoop()), control: control, master: master,
                                 sampleRate: sr, startMaster: 0)
        // The voice is at its level; the master starts silent and fades in.
        control.target.store(1)
        _ = render(kernel, seconds: 0.01) // let the level settle (slope is huge)
        master.move(to: 1, from: 0, over: Fades.start)
        let out = render(kernel, seconds: 3)
        #expect(out[0] < 0.001, "first sample is silent, not full volume")
        let maxStep = zip(out.dropFirst(), out).map { abs($0 - $1) }.max() ?? 1
        #expect(maxStep < 0.0005, "no jump anywhere in the fade (\(maxStep))")
        let atOneSecond = out[Int(sr)]
        #expect(atOneSecond > 0.02 && atOneSecond < 0.15)
        #expect(abs(out.last! - 0.5) < 0.001, "full level after the fade")
    }

    @Test func afterAStopEveryVoiceStartsFromSilenceAgain() {
        let master = MasterControl(); master.move(to: 1, from: 1, over: 0)
        let control = VoiceControl(); control.move(to: 1, over: 0)
        let kernel = VoiceKernel(id: "train", source: .loop(constantLoop()), control: control, master: master,
                                 sampleRate: sr, startMaster: 1)
        _ = render(kernel, seconds: 0.1)
        #expect(control.renderedMaster.load() == 1)
        // The engine stopped abruptly (sleep), then playback starts again with a fade.
        master.resetToSilence()
        master.move(to: 1, from: 0, over: Fades.start)
        let out = render(kernel, seconds: 0.05)
        #expect(out[0] < 0.001, "no jump back to full volume")
    }

    @Test func levelChangesRampOverTheirFade() {
        let master = MasterControl()
        master.move(to: 1, from: 1, over: 0)
        let control = VoiceControl()
        let kernel = VoiceKernel(id: "fire", source: .loop(constantLoop()), control: control, master: master,
                                 sampleRate: sr, startMaster: 1)
        control.move(to: 1, from: 0, over: Fades.mixChange)
        let out = render(kernel, seconds: 4)
        #expect(out[0] < 0.003, "the first sample is far below the target (-50 dB)")
        let half = out[Int(sr * 1.5)]
        #expect(abs(Double(half) - 0.5 * 0.5.squareRoot()) < 0.01, "halfway through a 3 s fade, half the power")
        #expect(abs(out[Int(sr * 3.2)] - 0.5) < 0.001)
        #expect(abs(control.renderedLevel.load() - 1) < 0.0001)
    }

    @Test func crossfadingTwoSoundsKeepsThePowerEven() throws {
        let master = MasterControl(); master.move(to: 1, from: 1, over: 0)
        let a = VoiceControl(), b = VoiceControl()
        a.move(to: 0.7, over: 0.001)
        let ka = VoiceKernel(id: "a", source: .noise(.pink), control: a, master: master, sampleRate: sr, startMaster: 1)
        let kb = VoiceKernel(id: "b", source: .noise(.white), control: b, master: master, sampleRate: sr, startMaster: 1)
        _ = render(ka, seconds: 0.5); _ = render(kb, seconds: 0.5)
        a.move(to: 0, over: Fades.mixChange); b.move(to: 0.7, over: Fades.mixChange)
        let oa = render(ka, seconds: 3.2), ob = render(kb, seconds: 3.2)
        var windows: [Double] = []
        var i = 0
        while i + 4410 <= oa.count {
            var acc = 0.0
            for k in i..<i + 4410 { let v = Double(oa[k] + ob[k]); acc += v * v }
            windows.append(acc); i += 4410
        }
        let spread = 10 * log10(windows.max()! / windows.min()!)
        #expect(spread < 3, "loudness moves \(spread) dB through the crossfade")
    }

    @Test func fadedOutVoicesReportSilence() {
        let master = MasterControl()
        master.move(to: 1, from: 1, over: 0)
        let control = VoiceControl()
        let kernel = VoiceKernel(id: "pink", source: .noise(.pink), control: control, master: master,
                                 sampleRate: sr, startMaster: 1)
        control.move(to: 0.6, from: 0, over: 0.1)
        _ = render(kernel, seconds: 0.5)
        #expect(!control.isSilent)
        control.move(to: 0, from: 0.6, over: 0.2)
        _ = render(kernel, seconds: 0.5)
        #expect(control.isSilent)
        var l = [Float](repeating: 1, count: 64), r = [Float](repeating: 1, count: 64)
        let silent = kernel.render(frames: 64, left: &l, right: &r)
        #expect(silent)
        #expect(l.allSatisfy { $0 == 0 })
    }

    @Test func loopsWrapSeamlessly() throws {
        var g = NoiseGenerator(color: .brown, seed: 9)
        let source = (0..<Int(sr * 3)).map { _ in g.next() }
        let loop = try LoopBuilder.build(channels: [source], overlap: Int(sr / 2), sampleRate: sr)
        let master = MasterControl(); master.move(to: 1, from: 1, over: 0)
        let control = VoiceControl(); control.move(to: 1, over: 0)
        let kernel = VoiceKernel(id: "wind", source: .loop(loop), control: control, master: master,
                                 sampleRate: sr, startMaster: 1, startPosition: loop.frames - 1000)
        _ = render(kernel, seconds: 0.001)
        let out = render(kernel, seconds: 0.1, block: 333)
        let steps = zip(out.dropFirst(), out).map { abs($0 - $1) }
        let typical = steps.sorted()[Int(Double(steps.count) * 0.999)]
        #expect(steps.max()! <= typical * 1.5 + 0.0001)
        #expect(kernel.loopPosition < loop.frames)
    }

    @Test func driftStaysWithinItsDepthAndEasesIn() {
        let master = MasterControl(); master.move(to: 1, from: 1, over: 0)
        master.drift.store(1)
        let control = VoiceControl(); control.move(to: 0.5, over: 0)
        let kernel = VoiceKernel(id: "waves", source: .loop(constantLoop(32_000)), control: control, master: master,
                                 sampleRate: sr, startMaster: 1)
        let out = Array(render(kernel, seconds: 120, block: 1024).dropFirst(4096))
        let base = Float(32_000.0 / 32_768.0) * LevelCurve.gain(0.5)
        let lo = Float(32_000.0 / 32_768.0) * LevelCurve.gain(0.5 * (1 - DriftGenerator.depth))
        let hi = Float(32_000.0 / 32_768.0) * LevelCurve.gain(0.5 * (1 + DriftGenerator.depth))
        #expect(out.allSatisfy { $0 >= lo - 0.0001 && $0 <= hi + 0.0001 })
        #expect((out.max()! - out.min()!) > base * 0.2, "drift is audible over two minutes")
        let maxStep = zip(out.dropFirst(), out).map { abs($0 - $1) }.max()!
        #expect(maxStep < 0.00005, "drift never steps")
    }

    /// The CPU budget: eight voices must render far faster than real time on the audio thread.
    @Test func eightVoicesRenderFarFasterThanRealTime() throws {
        let master = MasterControl(); master.move(to: 1, from: 1, over: 0); master.drift.store(1)
        var g = NoiseGenerator(color: .pink, seed: 1)
        let loop = try LoopBuilder.build(channels: [(0..<Int(sr * 30)).map { _ in g.next() }],
                                         overlap: Int(sr), sampleRate: sr)
        let kernels: [VoiceKernel] = (0..<8).map { i in
            let c = VoiceControl(); c.move(to: 0.5, over: 0)
            let source: VoiceKernel.Source = i < 5 ? .loop(loop) : .noise(NoiseColor.allCases[i - 5])
            return VoiceKernel(id: SoundID(rawValue: "v\(i)"), source: source, control: c, master: master,
                               sampleRate: sr, startMaster: 1)
        }
        let seconds = 20.0
        var l = [Float](repeating: 0, count: 512), r = [Float](repeating: 0, count: 512)
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            for _ in 0..<Int(seconds * sr / 512) {
                for k in kernels { k.render(frames: 512, left: &l, right: &r) }
            }
        }
        let fraction = Double(elapsed.components.attoseconds) / 1e18 / seconds + Double(elapsed.components.seconds) / seconds
        #if DEBUG
        let limit = 1.0 // unoptimised build on a busy Mac: only checks it runs; the release run checks the budget
        #else
        let limit = 0.005
        #endif
        print("8 voices: \(String(format: "%.3f", fraction * 100))% of one core in real time")
        #expect(fraction < limit)
    }
}

@Suite struct TimerTests {
    @Test func fadeRemainingOnlyDuringTheClosingFade() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        var timer = SessionTimer(mode: .sleep, duration: 600, start: t0) // a two-minute fade
        #expect(timer.fadeRemaining(at: t0.addingTimeInterval(479)) == nil)
        #expect(timer.fadeRemaining(at: t0.addingTimeInterval(480)) == 120)
        #expect(timer.fadeRemaining(at: t0.addingTimeInterval(590)) == 10)
        #expect(timer.fadeRemaining(at: t0.addingTimeInterval(700)) == 0)
        timer.pause(at: t0.addingTimeInterval(500))
        #expect(timer.fadeRemaining(at: t0.addingTimeInterval(500)) == nil)
    }

    @Test func sleepFadeIsSlowButBounded() {
        #expect(SessionTimer.sleepFade(for: 60) == 12)
        #expect(SessionTimer.sleepFade(for: 20) == 8)
        #expect(SessionTimer.sleepFade(for: 3600) == 120)
        #expect(SessionTimer(mode: .focus, duration: 1500).fadeDuration == Fades.stop)
    }

    @Test func pausingFreezesTheRemainingTime() {
        let t0 = Date(timeIntervalSince1970: 1_000)
        var timer = SessionTimer(mode: .sleep, duration: 600, start: t0)
        #expect(timer.remaining(at: t0.addingTimeInterval(100)) == 500)
        timer.pause(at: t0.addingTimeInterval(100))
        #expect(timer.remaining(at: t0.addingTimeInterval(400)) == 500)
        timer.resume(at: t0.addingTimeInterval(400))
        #expect(timer.endsAt == t0.addingTimeInterval(900))
        #expect(timer.fadeStart == t0.addingTimeInterval(900 - 120))
    }

    @Test func resumingDuringTheFadeRestartsTheFade() {
        let t0 = Date(timeIntervalSince1970: 0)
        var timer = SessionTimer(mode: .sleep, duration: 60, start: t0)
        timer.pause(at: t0.addingTimeInterval(55))
        timer.resume(at: t0.addingTimeInterval(70))
        #expect(timer.remaining(at: t0.addingTimeInterval(70)) == 12)
    }

    @Test func durationsAreClamped() {
        #expect(SessionTimer(mode: .focus, duration: 5).duration == 60)
        #expect(SessionTimer(mode: .focus, duration: 1e9).duration == 12 * 3600)
    }

    @Test func formatting() {
        #expect(SessionTimer.format(1500) == "25:00")
        #expect(SessionTimer.format(245) == "4:05")
        #expect(SessionTimer.format(5400) == "1:30:00")
        #expect(SessionTimer.format(0.2) == "0:01")
        #expect(SessionTimer.spoken(60) == "1 minute")
        #expect(SessionTimer.spoken(5400) == "1 hour 30 minutes")
        #expect(SessionTimer.spoken(7200) == "2 hours")
    }
}

@Suite struct KeyComboTests {
    @Test func displayAndSpeech() throws {
        let k = KeyCombo.defaultPlayPause
        #expect(k.display == "⌃⌥⌘M")
        #expect(k.spoken == "Control Option Command M")
        #expect(k.isUsable)
        #expect(!KeyCombo(keyCode: 0, modifiers: [.shift], key: "A").isUsable)
        let data = try JSONEncoder().encode(k)
        #expect(try JSONDecoder().decode(KeyCombo.self, from: data) == k)
    }
}
