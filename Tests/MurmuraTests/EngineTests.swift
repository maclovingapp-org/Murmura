import Foundation
import MurmuraCore
import Testing
@testable import Murmura

/// The whole audio graph, rendered offline: fades, mix changes, the limiter, stopping.
@MainActor @Suite(.serialized) struct EngineTests {
    let sr = 44_100.0

    func rms(_ x: ArraySlice<Float>) -> Double {
        (x.reduce(0.0) { $0 + Double($1 * $1) } / Double(max(x.count, 1))).squareRoot()
    }

    func waitForVoices(_ engine: AudioEngine, _ ids: Set<SoundID>) async {
        for _ in 0..<200 where !ids.isSubset(of: engine.activeVoiceIDs) { try? await Task.sleep(for: .milliseconds(20)) }
    }

    @Test func playingFadesInAndNeverStartsAtFullVolume() async throws {
        let engine = AudioEngine(offline: true)
        engine.apply(.init(levels: ["brown": 0.8, "rain": 0.6], playing: true, volume: 1), fade: Fades.start, masterFade: Fades.start)
        await waitForVoices(engine, ["brown", "rain"])
        let out = try engine.renderOffline(frames: Int(sr * 4)).left
        let first = rms(out[0..<2205]), atOne = rms(out[Int(sr)..<Int(sr) + 2205]), end = rms(out[Int(sr * 3.5)...])
        #expect(first < end * 0.05, "the first 50 ms are near silent (\(first) vs \(end))")
        #expect(atOne < end * 0.6, "still fading at one second")
        #expect(out.map(abs).max()! <= 1.0, "the limiter keeps the sum below full scale")
    }

    @Test func switchingMixesCrossfades() async throws {
        let engine = AudioEngine(offline: true)
        engine.apply(.init(levels: ["pink": 0.7], playing: true, volume: 1), fade: 0.01, masterFade: 0.01)
        _ = try engine.renderOffline(frames: Int(sr))
        engine.apply(.init(levels: ["white": 0.7], playing: true, volume: 1), fade: Fades.mixChange, masterFade: Fades.mixChange)
        let out = try engine.renderOffline(frames: Int(sr * 4)).left
        // Loudness stays within a few dB through the change: no gap, no jump.
        var windows: [Double] = []
        var i = 0
        while i + 4410 <= out.count { windows.append(rms(out[i..<i + 4410])); i += 4410 }
        let lo = windows.min()!, hi = windows.max()!
        #expect(20 * log10(hi / lo) < 3, "level wanders \(20 * log10(hi / lo)) dB during a crossfade")
        #expect(engine.renderedLevel("pink") == 0)
        #expect(engine.renderedLevel("white")! > 0.69)
    }

    @Test func pausingFadesOutToSilence() async throws {
        let engine = AudioEngine(offline: true)
        engine.apply(.init(levels: ["brown": 0.6], playing: true, volume: 0.8), fade: 0.01, masterFade: 0.01)
        _ = try engine.renderOffline(frames: Int(sr / 2))
        engine.apply(.init(levels: ["brown": 0.6], playing: false, volume: 0.8), fade: Fades.stop, masterFade: Fades.stop)
        let out = try engine.renderOffline(frames: Int(sr * 3)).left
        #expect(rms(out[0..<2205]) > 0.01, "still audible as the fade starts")
        #expect(rms(out[Int(sr * 2.2)...]) < 0.0001, "silent after the fade")
    }

    @Test func aTimerFadeUsesTheWholeFade() async throws {
        let engine = AudioEngine(offline: true)
        engine.apply(.init(levels: ["pink": 0.6], playing: true, volume: 1), fade: 0.01, masterFade: 0.01)
        _ = try engine.renderOffline(frames: Int(sr / 2))
        // What the model does when a 1-minute sleep timer reaches its 12-second fade.
        engine.apply(.init(levels: ["pink": 0.6], playing: true, volume: 0), fade: Fades.adjust, masterFade: 12)
        let out = try engine.renderOffline(frames: Int(sr * 13)).left
        let start = rms(out[0..<4410]), middle = rms(out[Int(sr * 6)..<Int(sr * 6) + 4410]), end = rms(out[Int(sr * 12.5)...])
        #expect(middle < start && middle > start * 0.1, "halfway through, it is quieter but still there")
        #expect(end < 0.0001)
    }
}

/// The model's own behaviour (fixtures, offline audio).
@MainActor @Suite(.serialized) struct ModelTests {
    @Test func buildingSavingAndSwitchingMixes() throws {
        let model = AppModel(environment: .fixtures(offline: true))
        let undo = UndoManager()
        undo.groupsByEvent = false
        let id = model.newMix(undo: nil)
        for (sound, level) in [("rain", 0.5), ("fire", 0.3), ("wind", 0.2), ("brown", 0.15), ("night", 0.25)] {
            model.setLevel(level, for: SoundID(rawValue: sound), undo: nil)
        }
        #expect(model.current.activeSounds.count == 5)
        model.rename(id, to: "Five sounds", undo: nil)
        model.saveNow()
        model.select(BuiltInMixes.all[1].id)
        #expect(model.current.name == "Night train")
        model.select(id)
        #expect(model.current.level("fire") == 0.3, "levels are remembered per mix")
        let reloaded = model.environment.store.load().0
        #expect(reloaded.mix(id: id)?.name == "Five sounds")

        undo.beginUndoGrouping()
        model.setLevel(0.9, for: "fire", undo: undo)
        undo.endUndoGrouping()
        undo.undo()
        #expect(model.current.level("fire") == 0.3, "undo restores the level")
    }

    @Test func playNeedsASoundAndSaysWhy() {
        let model = AppModel(environment: .fixtures(offline: true))
        model.newMix(undo: nil)
        #expect(!model.canPlay)
        #expect(model.playDisabledReason == "Turn up a sound first.")
        model.play()
        #expect(!model.isPlaying)
        model.setLevel(0.4, for: "pink", undo: nil)
        model.play()
        #expect(model.isPlaying)
    }

    @Test func timerPausesWithPlaybackAndCanBeCancelled() {
        let model = AppModel(environment: .fixtures(offline: true))
        model.select(BuiltInMixes.all[5].id)
        model.startTimer(mode: .sleep, minutes: 1)
        #expect(model.isPlaying, "starting a timer starts playback")
        #expect(model.timer?.fadeDuration == 12)
        model.pause()
        #expect(model.timer?.isRunning == false)
        model.cancelTimer()
        #expect(model.timer == nil)
    }

    @Test func microphoneSleepAndOutputPausesResumeOnlyWhenTheyCaused() {
        let model = AppModel(environment: .fixtures(offline: true))
        model.select(BuiltInMixes.all[5].id)
        model.play()
        model.willSleep()
        #expect(!model.isPlaying && model.pauseReason == .sleep)
        model.pause()
        model.play()
        model.pause(reason: .user)
        model.didWake()
        #expect(model.pauseReason == .user, "waking never restarts sound the person paused")
    }

    @Test func deletingAMixCanBeUndone() {
        let model = AppModel(environment: .fixtures(offline: true))
        let undo = UndoManager()
        undo.groupsByEvent = false
        let count = model.userMixes.count
        let victim = model.userMixes[0].id
        undo.beginUndoGrouping()
        model.deleteMix(victim, undo: undo)
        undo.endUndoGrouping()
        #expect(model.userMixes.count == count - 1)
        undo.undo()
        #expect(model.userMixes.first?.id == victim)
    }
}
