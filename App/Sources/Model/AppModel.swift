import AppKit
import CoreAudio
import MurmuraCore
import Observation
import os

/// Everything the windows, the menu bar panel, the menus, media keys and Shortcuts act on.
@MainActor @Observable
final class AppModel {
    /// The one model. App Intents reach it here.
    static let shared = AppModel(environment: .current)

    struct Notice: Identifiable, Equatable {
        enum Action: Equatable { case showFile(URL), playOnDefaultOutput, openLoginItems }
        let id = UUID()
        let text: String
        var actionTitle: String?
        var action: Action?
    }

    enum PauseReason { case user, microphone, sleep, timer, outputGone }

    /// Where the model keeps things: the real places, or a throwaway fixture set (Debug) that never touches them.
    struct Environment {
        let store: LibraryStore
        let defaults: UserDefaults
        let fixtures: Bool
        let offlineAudio: Bool

        static var current: Environment {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-MurmuraFixtures") || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
                return .fixtures(offline: ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil)
            }
            #endif
            let url = (try? LibraryStore.defaultURL()) ?? FileManager.default.temporaryDirectory.appendingPathComponent("Mixes.json")
            return Environment(store: LibraryStore(fileURL: url), defaults: .standard, fixtures: false, offlineAudio: false)
        }

        static func fixtures(offline: Bool) -> Environment {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("MurmuraFixtures-\(ProcessInfo.processInfo.processIdentifier)")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let suite = "com.macloving.murmura.fixtures"
            let defaults = UserDefaults(suiteName: suite)!
            defaults.removePersistentDomain(forName: suite)
            return Environment(store: LibraryStore(fileURL: dir.appendingPathComponent("Mixes.json")), defaults: defaults,
                               fixtures: true, offlineAudio: offline)
        }
    }

    // MARK: State

    private(set) var library: MixLibrary
    private(set) var isReadOnly = false
    private(set) var isPlaying = false
    private(set) var hasPlayed = false
    private(set) var pauseReason: PauseReason?
    private(set) var timer: SessionTimer?
    private(set) var preparing: Set<SoundID> = []
    private(set) var failed: [SoundID: String] = [:]
    var notices: [Notice] = []
    /// Set while a band is being dragged, so the window can show the live value.
    private(set) var adjusting: SoundID?
    /// The mix whose name is being edited in the sidebar.
    var renamingID: String?

    var volume: Double { didSet { prefs.volume = volume; pushAudio(fade: Fades.adjust, masterFade: Fades.adjust, volumeOverride: volume) } }
    var drift: Bool { didSet { prefs.drift = drift; audio.drift = drift } }
    var pauseForMicrophone: Bool {
        didSet { prefs.pauseForMicrophone = pauseForMicrophone; updateMicrophoneMonitoring() }
    }
    var resumeOnLaunch: Bool { didSet { prefs.resumeOnLaunch = resumeOnLaunch } }
    var textSize: TextSize { didSet { prefs.textSize = textSize } }
    var shortcut: KeyCombo? { didSet { prefs.shortcut = shortcut; registerShortcut() } }
    private(set) var shortcutProblem: String?
    var openAtLogin: Bool {
        didSet {
            guard openAtLogin != oldValue, !environment.fixtures else { return }
            if let problem = LoginItem.set(openAtLogin) {
                notices.append(Notice(text: problem, actionTitle: "Open Login Items", action: .openLoginItems))
                openAtLogin = LoginItem.isEnabled
            }
        }
    }
    /// nil follows the system default output.
    private(set) var outputUID: String?

    let outputs = OutputDevices()
    let microphone = MicrophoneMonitor()

    @ObservationIgnored let environment: Environment
    @ObservationIgnored private let prefs: Preferences
    @ObservationIgnored let audio: AudioEngine
    @ObservationIgnored private let nowPlaying = NowPlaying()
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var dragStart: (mix: String, levels: [String: Double])?
    @ObservationIgnored private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored private let log = Logger(subsystem: "com.macloving.murmura", category: "model")

    init(environment: Environment) {
        self.environment = environment
        prefs = Preferences(defaults: environment.defaults)
        audio = AudioEngine(offline: environment.offlineAudio)
        let (loaded, outcome) = environment.store.load()
        library = loaded
        volume = prefs.volume
        drift = prefs.drift
        pauseForMicrophone = prefs.pauseForMicrophone
        resumeOnLaunch = prefs.resumeOnLaunch
        textSize = prefs.textSize
        shortcut = prefs.shortcut
        openAtLogin = environment.fixtures ? false : LoginItem.isEnabled
        outputUID = prefs.outputUID
        if environment.fixtures, outcome == .fresh { Fixtures.populate(&library) }
        nowPlaying.isEnabled = !environment.offlineAudio
        report(outcome)
        audio.drift = drift
        wireAudio()
    }

    /// Called once the app has launched (not in tests).
    func start() {
        registerShortcut()
        nowPlaying.install(.init(play: { [weak self] in self?.play() }, pause: { [weak self] in self?.pause() },
                                 toggle: { [weak self] in self?.togglePlay() },
                                 next: { [weak self] in self?.stepMix(1) }, previous: { [weak self] in self?.stepMix(-1) }))
        observeWorkspace()
        updateMicrophoneMonitoring()
        outputs.onChange = { [weak self] in self?.outputsChanged() }
        applyOutput()
        // Prepare every loop once, quietly, so any sound starts at once later (a one-off after install or update).
        let resources = Catalog.all.compactMap { sound -> String? in
            if case let .recording(resource) = sound.source, !LoopCache.isPrepared(resource) { return resource } else { return nil }
        }
        Task.detached(priority: .background) {
            await LoopCache.shared.pruneStale()
            try? await Task.sleep(for: .seconds(5))
            for resource in resources { _ = try? await LoopCache.shared.loop(resource) }
        }
        if resumeOnLaunch && prefs.wasPlaying && !library.current.isSilent {
            play()
        } else {
            prewarm()
        }
    }

    // MARK: Reading

    var current: Mix { library.current }
    var mixes: [Mix] { library.mixes }
    var builtInMixes: [Mix] { library.mixes.filter { $0.kind == .builtIn } }
    var userMixes: [Mix] { library.userMixes }
    var isCurrentEdited: Bool { current.kind == .builtIn && library.isEdited(current.id) }

    func level(_ sound: SoundID) -> Double { current.level(sound) }

    var canPlay: Bool { playDisabledReason == nil }

    /// Why Play is unavailable, in words (shown as its tooltip and spoken by VoiceOver).
    var playDisabledReason: String? {
        if current.isSilent { return "Turn up a sound first." }
        return nil
    }

    // MARK: Playback

    func togglePlay() { isPlaying ? pause() : play() }

    func play() {
        guard canPlay else { return }
        isPlaying = true
        hasPlayed = true
        pauseReason = nil
        if timer != nil { timer?.resume(); scheduleTimer() }
        pushAudio(fade: Fades.start, masterFade: Fades.start, volumeOverride: volume)
        playStateChanged()
    }

    func pause(reason: PauseReason = .user, fade: Double = Fades.stop) {
        guard isPlaying else { return }
        isPlaying = false
        pauseReason = reason
        timer?.pause()
        timerTask?.cancel()
        pushAudio(fade: fade, masterFade: fade)
        playStateChanged()
    }

    private func playStateChanged() {
        prefs.wasPlaying = isPlaying
        nowPlaying.update(mixName: current.name, playing: isPlaying, hasPlayed: hasPlayed)
    }

    /// Sends the current mix to the engine.
    private func pushAudio(fade: Double, masterFade: Double, volumeOverride: Double? = nil) {
        var levels: [SoundID: Double] = [:]
        for sound in Catalog.all { let v = current.level(sound.id); if v > 0 { levels[sound.id] = v } }
        var volumeOverride = volumeOverride, masterFade = masterFade
        if isPlaying, volumeOverride == nil, let left = timer?.fadeRemaining() {
            // Changing a sound or the mix during the timer's closing fade must not bring the full volume back.
            volumeOverride = 0
            masterFade = max(0.5, left)
        }
        audio.apply(.init(levels: levels, playing: isPlaying, volume: volumeOverride ?? volume),
                    fade: fade, masterFade: masterFade)
    }

    private func prewarm() {
        // Prepare the current mix's loops in the background so Play starts at once.
        for sound in current.activeSounds {
            if case let .recording(resource) = sound.source {
                Task.detached(priority: .utility) { _ = try? await LoopCache.shared.loop(resource) }
            }
        }
    }

    private func wireAudio() {
        audio.onPreparingChanged = { [weak self] in self?.preparing = $0 }
        audio.onSoundFailed = { [weak self] id, message in self?.failed[id] = message }
        audio.onProblem = { [weak self] message in
            guard let self else { return }
            self.notices.append(Notice(text: message))
            if self.isPlaying { self.pause(reason: .outputGone, fade: 0.05) }
        }
    }

    // MARK: Mixes

    func select(_ id: String) {
        guard id != library.currentMixID, library.mix(id: id) != nil else { return }
        library.select(id)
        failed = [:]
        changed(fade: Fades.mixChange)
        nowPlaying.update(mixName: current.name, playing: isPlaying, hasPlayed: hasPlayed)
        if !isPlaying { prewarm() }
    }

    func stepMix(_ delta: Int) {
        let all = mixes
        guard let i = all.firstIndex(where: { $0.id == current.id }), !all.isEmpty else { return }
        select(all[(i + delta + all.count) % all.count].id)
    }

    enum AdjustPhase { case began, changed, ended, single }

    /// Sets a level on the current mix (dragging a band, the keyboard, VoiceOver, Shortcuts).
    func setLevel(_ value: Double, for sound: SoundID, phase: AdjustPhase = .single, undo: UndoManager? = nil) {
        if phase == .began || phase == .single || dragStart == nil {
            dragStart = (current.id, current.levels)
        }
        adjusting = phase == .ended || phase == .single ? nil : sound
        let wasSilent = current.isSilent
        library.setLevel(value, for: sound)
        if phase == .ended || phase == .single, let start = dragStart {
            dragStart = nil
            if start.levels != library.mix(id: start.mix)?.levels {
                registerUndo(undo, name: "Change Level") { model in model.restoreLevels(start.mix, start.levels, undo: undo) }
            }
        }
        changed(fade: Fades.adjust)
        // Turning up the first sound of a silent mix while "playing" keeps playing; nothing else starts by itself.
        if wasSilent && isPlaying { pushAudio(fade: Fades.start, masterFade: Fades.start) }
    }

    private func restoreLevels(_ mixID: String, _ levels: [String: Double], undo: UndoManager?) {
        let before = library.mix(id: mixID)?.levels ?? [:]
        library.select(mixID)
        library.replaceLevels(of: mixID, with: levels)
        registerUndo(undo, name: "Change Level") { model in model.restoreLevels(mixID, before, undo: undo) }
        changed(fade: Fades.mixChange)
    }

    /// Turns every sound in the current mix off.
    func turnOffAll(undo: UndoManager?) {
        let id = current.id, before = current.levels
        guard !before.isEmpty else { return }
        library.replaceLevels(of: id, with: [:])
        registerUndo(undo, name: "Turn Off All Sounds") { model in model.restoreLevels(id, before, undo: undo) }
        changed(fade: Fades.stop)
    }

    func restoreOriginal(undo: UndoManager?) {
        let id = current.id, before = current.levels
        library.restoreOriginal(id)
        registerUndo(undo, name: "Restore Original") { model in model.restoreLevels(id, before, undo: undo) }
        changed(fade: Fades.mixChange)
    }

    /// A new, empty mix.
    @discardableResult
    func newMix(undo: UndoManager?) -> String { addMix(name: "New mix", levels: [:], undo: undo) }

    /// A copy of the current mix under a new name.
    @discardableResult
    func saveAsNew(name: String? = nil, undo: UndoManager?) -> String {
        addMix(name: name ?? current.name, levels: current.levels, undo: undo)
    }

    private func addMix(name: String, levels: [String: Double], undo: UndoManager?) -> String {
        guard !isReadOnly else { return current.id }
        let previous = current.id
        let id = library.add(name: name, levels: levels)
        registerUndo(undo, name: "New Mix") { model in model.deleteMix(id, undo: undo); model.select(previous) }
        changed(fade: Fades.mixChange)
        return id
    }

    func rename(_ id: String, to name: String, undo: UndoManager?) {
        guard let old = library.mix(id: id)?.name, old != name else { return }
        library.rename(id, to: name)
        registerUndo(undo, name: "Rename Mix") { model in model.rename(id, to: old, undo: undo) }
        scheduleSave()
    }

    func deleteMix(_ id: String, undo: UndoManager?) {
        let wasCurrent = id == current.id
        guard let removed = library.delete(id) else { return }
        registerUndo(undo, name: "Delete Mix") { model in
            model.library.insert(removed.mix, at: removed.index)
            model.select(removed.mix.id)
            model.scheduleSave()
        }
        if wasCurrent { changed(fade: Fades.mixChange) } else { scheduleSave() }
    }

    func moveUserMix(_ id: String, before targetID: String?) {
        guard let from = library.userMixes.firstIndex(where: { $0.id == id }) else { return }
        var to = targetID.flatMap { t in library.userMixes.firstIndex { $0.id == t } } ?? library.userMixes.count
        if to > from { to -= 1 }
        library.moveUserMix(from: from, to: to)
        scheduleSave()
    }

    private func registerUndo(_ undo: UndoManager?, name: String, _ body: @escaping @MainActor (AppModel) -> Void) {
        guard let undo else { return }
        undo.registerUndo(withTarget: self) { model in MainActor.assumeIsolated { body(model) } }
        undo.setActionName(name)
    }

    private func changed(fade: Double) {
        if current.isSilent && isPlaying {
            // Nothing left to hear: let the sounds fade, keep the play state so the next sound comes straight in.
        }
        pushAudio(fade: fade, masterFade: fade)
        scheduleSave()
    }

    // MARK: Saving

    private func scheduleSave() {
        guard !isReadOnly else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        guard !isReadOnly else { return }
        saveTask?.cancel()
        do { try environment.store.save(library) } catch {
            log.error("Saving mixes failed")
            if !notices.contains(where: { $0.text.hasPrefix("Murmura couldn't save") }) {
                notices.append(Notice(text: "Murmura couldn't save your mixes. Your changes are kept while it stays open."))
            }
        }
    }

    private func report(_ outcome: LibraryStore.LoadOutcome) {
        switch outcome {
        case .fresh, .loaded: break
        case let .damaged(movedTo):
            if let movedTo {
                notices.append(Notice(text: "Your mixes file was damaged, so Murmura set it aside and started fresh.",
                                      actionTitle: "Show File", action: .showFile(movedTo)))
            } else {
                notices.append(Notice(text: "Your mixes file was damaged and couldn't be moved aside. Murmura started fresh."))
            }
        case let .newerFormat(format):
            isReadOnly = true
            notices.append(Notice(text: "Your mixes were saved by a newer Murmura (format \(format)). You can listen, but changes won't be saved until you update."))
        }
    }

    func perform(_ action: Notice.Action, for notice: Notice) {
        switch action {
        case let .showFile(url): NSWorkspace.shared.activateFileViewerSelecting([url])
        case .playOnDefaultOutput: selectOutput(uid: nil); play()
        case .openLoginItems: LoginItem.openSettings()
        }
        dismiss(notice)
    }

    func dismiss(_ notice: Notice) { notices.removeAll { $0.id == notice.id } }

    // MARK: Timer

    func startTimer(mode: SessionTimer.Mode, minutes: Int) {
        prefs.timerMode = mode
        prefs.timerMinutes = minutes
        timer = SessionTimer(mode: mode, duration: Double(minutes) * 60, running: isPlaying)
        if isPlaying { scheduleTimer() } else if canPlay { play() }
        pushAudio(fade: Fades.adjust, masterFade: Fades.adjust)
    }

    func cancelTimer() {
        timerTask?.cancel()
        timer = nil
        pushAudio(fade: Fades.adjust, masterFade: Fades.quick) // undo a fade that had begun
    }

    var lastTimerMode: SessionTimer.Mode { prefs.timerMode }
    var lastTimerMinutes: Int { prefs.timerMinutes }

    private func scheduleTimer() {
        timerTask?.cancel()
        guard let timer, let fadeStart = timer.fadeStart, let end = timer.endsAt else { return }
        timerTask = Task { [weak self] in
            let untilFade = fadeStart.timeIntervalSinceNow
            if untilFade > 0 { try? await Task.sleep(for: .seconds(untilFade)) }
            guard !Task.isCancelled, let self else { return }
            // The closing fade: the master glides to silence over what is left.
            self.pushAudio(fade: Fades.adjust, masterFade: max(0.5, end.timeIntervalSinceNow), volumeOverride: 0)
            let untilEnd = end.timeIntervalSinceNow
            if untilEnd > 0 { try? await Task.sleep(for: .seconds(untilEnd)) }
            guard !Task.isCancelled else { return }
            self.timer = nil
            self.pause(reason: .timer, fade: 0.2)
        }
    }

    // MARK: Output

    var outputName: String {
        if let uid = outputUID {
            return outputs.device(uid: uid)?.name ?? prefs.outputName ?? "Disconnected output"
        }
        return outputs.systemDefaultName.map { "System output (\($0))" } ?? "System output"
    }

    var isOutputMissing: Bool { outputUID != nil && outputs.device(uid: outputUID) == nil }

    func selectOutput(uid: String?) {
        outputUID = uid
        prefs.outputUID = uid
        prefs.outputName = outputs.device(uid: uid)?.name
        applyOutput()
    }

    private func applyOutput() {
        audio.setOutputDevice(outputs.device(uid: outputUID)?.id)
    }

    private func outputsChanged() {
        if isOutputMissing {
            if isPlaying {
                pause(reason: .outputGone, fade: 0.05)
                let name = prefs.outputName ?? "Your chosen output"
                notices.append(Notice(text: "\(name) was disconnected, so Murmura paused.",
                                      actionTitle: "Play on System Output", action: .playOnDefaultOutput))
            }
        } else if outputUID == nil {
            applyOutput()
        } else if pauseReason == .outputGone {
            // The chosen output came back.
            applyOutput()
            notices.removeAll { $0.action == .playOnDefaultOutput }
        }
    }

    // MARK: Microphone

    private func updateMicrophoneMonitoring() {
        guard !environment.offlineAudio else { return }
        if pauseForMicrophone {
            microphone.onChange = { [weak self] inUse in self?.microphoneChanged(inUse) }
            microphone.start()
        } else {
            microphone.stop()
            if pauseReason == .microphone { play() }
        }
    }

    private func microphoneChanged(_ inUse: Bool) {
        guard pauseForMicrophone else { return }
        if inUse, isPlaying {
            pause(reason: .microphone, fade: Fades.quick)
        } else if !inUse, pauseReason == .microphone {
            play()
        }
    }

    // MARK: Sleep and wake

    private func observeWorkspace() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.willSleep() }
        })
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.didWake() }
        })
    }

    func willSleep() {
        guard isPlaying else { return }
        pause(reason: .sleep, fade: 0.05)
        audio.stopNow()
    }

    func didWake() {
        guard pauseReason == .sleep else { return }
        // Give the audio hardware a moment to come back, then fade in.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard let self, self.pauseReason == .sleep else { return }
            self.outputs.refresh()
            self.applyOutput()
            self.play()
        }
    }

    // MARK: Shortcut

    private func registerShortcut() {
        guard !environment.offlineAudio else { return }
        let ok = HotKey.shared.register(shortcut) { [weak self] in self?.togglePlay() }
        shortcutProblem = ok ? nil : "\(shortcut?.display ?? "That shortcut") is already used by another app. Choose another."
    }
}
