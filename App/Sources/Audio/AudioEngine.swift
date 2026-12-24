import AVFoundation
import CoreAudio
import MurmuraCore
import os

/// Hosts the AVAudioEngine: one source node per sound that is playing, into the main mixer, through a
/// peak limiter to the output. The engine runs only while something can be heard; when playback pauses or the
/// last sound fades out, it stops entirely (zero CPU).
@MainActor
final class AudioEngine {
    struct Desired: Equatable {
        var levels: [SoundID: Double]
        var playing: Bool
        var volume: Double
    }

    /// Something went wrong that the person should hear about (shown as a notice).
    var onProblem: ((String) -> Void)?
    /// A sound couldn't be prepared.
    var onSoundFailed: ((SoundID, String) -> Void)?
    /// Sounds being prepared for the first time (for a loading state on their bands).
    var onPreparingChanged: ((Set<SoundID>) -> Void)?
    /// The engine started or stopped (for measurements and tests).
    var onRunningChanged: ((Bool) -> Void)?

    private let engine = AVAudioEngine()
    private let master = MasterControl()
    private let limiter: AVAudioUnitEffect
    private var voices: [SoundID: Voice] = [:]
    private var desired = Desired(levels: [:], playing: false, volume: 0.8)
    private var masterTarget: Float = 0
    private var preparing: Set<SoundID> = [] { didSet { onPreparingChanged?(preparing) } }
    private var stopTask: Task<Void, Never>?
    private var outputDevice: AudioDeviceID?
    /// The device the output unit was last set to.
    private var appliedDevice: AudioDeviceID?
    private let offline: Bool
    private var configObserver: NSObjectProtocol?
    private let log = Logger(subsystem: "com.macloving.murmura", category: "audio")

    /// The last error code from starting the engine (for the Debug journey log).
    private(set) var lastStartError: Int?

    private(set) var isRunning = false { didSet { if oldValue != isRunning { onRunningChanged?(isRunning) } } }

    final class Voice {
        let id: SoundID
        let kernel: VoiceKernel
        let node: AVAudioSourceNode
        var target: Float = 0
        var removal: Task<Void, Never>?
        init(id: SoundID, kernel: VoiceKernel, node: AVAudioSourceNode) {
            self.id = id
            self.kernel = kernel
            self.node = node
        }
    }

    /// - Parameter offline: renders on demand instead of to a device (tests and measurements).
    init(offline: Bool = false) {
        self.offline = offline
        let desc = AudioComponentDescription(componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
                                             componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
        limiter = AVAudioUnitEffect(audioComponentDescription: desc)
        engine.attach(limiter)
        if offline {
            let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
            try? engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        }
        connectOutput()
        configObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                                                queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.configurationChanged() }
        }
    }

    /// Mixer → limiter → output, in the output's own format (sample rate and channels), so a device with a
    /// different rate doesn't fail to start. The mixer converts every source to it.
    private func connectOutput() {
        engine.disconnectNodeOutput(engine.mainMixerNode)
        engine.disconnectNodeOutput(limiter)
        let hardware = engine.outputNode.outputFormat(forBus: 0)
        let format = hardware.sampleRate > 0
            ? AVAudioFormat(standardFormatWithSampleRate: hardware.sampleRate, channels: 2)
            : nil
        engine.connect(engine.mainMixerNode, to: limiter, format: format)
        engine.connect(limiter, to: engine.outputNode, format: format)
    }

    // MARK: - The one entry point

    /// Brings the engine to the desired state, fading levels over `fade` seconds and the master (play, pause,
    /// volume) over `masterFade` seconds.
    func apply(_ next: Desired, fade: Double, masterFade: Double) {
        let previous = desired
        desired = next
        let audible = next.playing && next.levels.values.contains { $0 > 0 }

        // Levels.
        for sound in Catalog.all {
            let level = Float(next.levels[sound.id] ?? 0)
            if level > 0 {
                if let voice = voices[sound.id] {
                    voice.removal?.cancel(); voice.removal = nil
                    voice.kernel.control.move(to: level, from: voice.target, over: fade)
                    voice.target = level
                } else if audible || previous.playing {
                    addVoice(for: sound, fadeIn: fade)
                }
            } else if let voice = voices[sound.id], voice.target > 0 || voice.removal == nil {
                voice.kernel.control.move(to: 0, from: voice.target, over: fade)
                voice.target = 0
                scheduleRemoval(voice, after: isRunning ? fade : 0)
            }
        }

        // Master.
        if audible {
            stopTask?.cancel(); stopTask = nil
            startIfNeeded()
            let target = Float(next.volume)
            if target != masterTarget {
                master.move(to: target, from: masterTarget, over: masterFade)
                masterTarget = target
            }
        } else if masterTarget != 0 || isRunning {
            let fadeOut = next.playing ? fade : masterFade
            if next.playing {
                // Still "playing" but every level went to zero: let the voices fade, then stop.
            } else {
                master.move(to: 0, from: masterTarget, over: masterFade)
                masterTarget = 0
            }
            scheduleStop(after: fadeOut)
        }
    }

    var drift: Bool = false {
        didSet { master.drift.store(drift ? 1 : 0) }
    }

    // MARK: - Voices

    private func addVoice(for sound: Sound, fadeIn: Double) {
        switch sound.source {
        case let .noise(color):
            attach(sound: sound, source: .noise(color), sampleRate: 44_100, fadeIn: fadeIn)
        case let .recording(resource):
            guard !preparing.contains(sound.id) else { return }
            if !LoopCache.isPrepared(resource) { preparing.insert(sound.id) }
            Task { [weak self] in
                do {
                    let loop = try await LoopCache.shared.loop(resource)
                    guard let self else { return }
                    self.preparing.remove(sound.id)
                    // The person may have moved on while the loop was being prepared.
                    guard (self.desired.levels[sound.id] ?? 0) > 0, self.voices[sound.id] == nil else { return }
                    self.attach(sound: sound, source: .loop(loop), sampleRate: loop.sampleRate, fadeIn: fadeIn)
                } catch {
                    guard let self else { return }
                    self.preparing.remove(sound.id)
                    self.onSoundFailed?(sound.id, error.localizedDescription)
                    self.log.error("Couldn't prepare \(resource, privacy: .public)")
                }
            }
        }
    }

    private func attach(sound: Sound, source: VoiceKernel.Source, sampleRate: Double, fadeIn: Double) {
        let control = VoiceControl()
        let level = Float(desired.levels[sound.id] ?? 0)
        // A sound joining a mix that is already audible starts from the current master and fades its own level in;
        // when playback is starting, the master fade-in covers it.
        let starting = !isRunning || masterTarget == 0
        let startMaster = starting ? 0 : masterTarget
        let kernel = VoiceKernel(id: sound.id, source: source, control: control, master: master,
                                 sampleRate: sampleRate, startMaster: startMaster,
                                 startPosition: Int.random(in: 0..<1_000_000))
        control.move(to: level, from: 0, over: starting ? 0.001 : fadeIn)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
        let node = Self.makeNode(kernel: kernel, format: format)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        let voice = Voice(id: sound.id, kernel: kernel, node: node)
        voice.target = level
        voices[sound.id] = voice
        if desired.playing && level > 0 { startIfNeeded() }
    }

    /// Built outside the main actor so the render block carries no actor isolation (it runs on the audio thread).
    private nonisolated static func makeNode(kernel: VoiceKernel, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { isSilence, _, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard buffers.count >= 2,
                  let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[1].mData?.assumingMemoryBound(to: Float.self) else {
                return kAudioUnitErr_InvalidParameter
            }
            isSilence.pointee = ObjCBool(kernel.render(frames: Int(frameCount), left: left, right: right))
            return noErr
        }
    }

    private func scheduleRemoval(_ voice: Voice, after seconds: Double) {
        voice.removal?.cancel()
        voice.removal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds + 0.15))
            guard !Task.isCancelled, let self, self.voices[voice.id] === voice, voice.target == 0 else { return }
            self.engine.disconnectNodeOutput(voice.node)
            self.engine.detach(voice.node)
            self.voices[voice.id] = nil
        }
    }

    // MARK: - Running

    private func startIfNeeded() {
        stopTask?.cancel(); stopTask = nil
        guard !isRunning, !voices.isEmpty else { return }
        if offline { isRunning = true; return }
        do {
            if let outputDevice { try? engine.outputNode.auAudioUnit.setDeviceID(outputDevice) }
            engine.prepare()
            try engine.start()
            isRunning = true
        } catch {
            lastStartError = (error as NSError).code
            log.error("Engine start failed: \(error.localizedDescription, privacy: .public)")
            onProblem?("Murmura couldn't start sound on this output. Choose another output in Settings.")
        }
    }

    private func scheduleStop(after seconds: Double) {
        stopTask?.cancel()
        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds + 0.2))
            guard !Task.isCancelled, let self else { return }
            let audible = self.desired.playing && self.desired.levels.values.contains { $0 > 0 }
            guard !audible else { return }
            self.stopNow()
        }
    }

    /// Stops the engine at once (after a fade has finished, or before sleep).
    func stopNow() {
        stopTask?.cancel(); stopTask = nil
        if isRunning && !offline { engine.stop() }
        isRunning = false
        masterTarget = 0
        master.resetToSilence()
        // Voices that have faded out are no longer needed.
        for (id, voice) in voices where voice.target == 0 {
            engine.disconnectNodeOutput(voice.node)
            engine.detach(voice.node)
            voices[id] = nil
        }
    }

    // MARK: - Output device

    /// nil follows the system's default output.
    func setOutputDevice(_ id: AudioDeviceID?) {
        guard id != outputDevice || id == nil else { return }
        outputDevice = id
        let target = id ?? OutputDevices.systemDefaultOutput()
        guard !offline, let target else { return }
        // This runs whenever any audio device comes or goes (a webcam, another app's private device). Sound that is
        // already on the right output must not be interrupted for that.
        guard !isRunning || target != appliedDevice else { return }
        let wasRunning = isRunning
        if wasRunning { engine.stop(); isRunning = false }
        do {
            try engine.outputNode.auAudioUnit.setDeviceID(target)
            appliedDevice = target
        } catch {
            appliedDevice = nil
            log.error("Couldn't switch output: \(error.localizedDescription, privacy: .public)")
            onProblem?("Murmura couldn't switch to that output.")
        }
        connectOutput()
        if wasRunning { restartAfterChange() }
    }

    private func configurationChanged() {
        // The output's format or device changed (headphones plugged in, sample rate changed). The engine has
        // stopped itself; reconnect and carry on with a short fade so nothing jumps.
        log.info("Audio configuration changed")
        let wasRunning = isRunning
        isRunning = false
        if let outputDevice { try? engine.outputNode.auAudioUnit.setDeviceID(outputDevice) }
        connectOutput()
        if wasRunning { restartAfterChange() }
    }

    private func restartAfterChange() {
        master.resetToSilence()
        let target = masterTarget
        masterTarget = 0
        startIfNeeded()
        if isRunning {
            master.move(to: target, from: 0, over: Fades.quick)
            masterTarget = target
        }
    }

    // MARK: - Inspection (tests, measurements, the Debug menu)

    var activeVoiceIDs: Set<SoundID> { Set(voices.keys) }

    func renderedLevel(_ id: SoundID) -> Float? { voices[id]?.kernel.control.renderedLevel.load() }

    /// The loudest master level any voice reached in its last render (0 when silent or stopped).
    var renderedMaster: Float { voices.values.map { $0.kernel.control.renderedMaster.load() }.max() ?? 0 }

    /// Offline only: renders `frames` frames of the whole graph (limiter included).
    func renderOffline(frames: Int) throws -> (left: [Float], right: [Float]) {
        precondition(offline)
        if !engine.isRunning { try engine.start() }
        let format = engine.manualRenderingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { return ([], []) }
        var left: [Float] = [], right: [Float] = []
        left.reserveCapacity(frames); right.reserveCapacity(frames)
        var remaining = frames
        while remaining > 0 {
            let n = AVAudioFrameCount(min(4096, remaining))
            _ = try engine.renderOffline(n, to: buffer)
            let l = buffer.floatChannelData![0], r = buffer.floatChannelData![1]
            left.append(contentsOf: UnsafeBufferPointer(start: l, count: Int(buffer.frameLength)))
            right.append(contentsOf: UnsafeBufferPointer(start: r, count: Int(buffer.frameLength)))
            remaining -= Int(buffer.frameLength)
        }
        return (left, right)
    }
}
