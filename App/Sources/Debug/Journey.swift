#if DEBUG
import AppKit
import Darwin
import MurmuraCore

/// `-MurmuraFixtures -MurmuraJourney <log file>`: walks the acceptance journeys that don't need a person's hands,
/// in the real app with real audio output, and logs what happened with CPU, memory and timing measurements.
/// Opens no windows and takes no focus. Volume is kept low.
@MainActor
enum Journey {
    static var log: FileHandle?
    static let t0 = Date()

    static func say(_ s: String) {
        let line = String(format: "[%7.2f] ", Date().timeIntervalSince(t0)) + s + "\n"
        log?.write(Data(line.utf8))
    }

    static func cpuSeconds() -> Double {
        var u = rusage()
        getrusage(RUSAGE_SELF, &u)
        return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
    }

    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }

    /// CPU use of the whole process over `seconds`, in percent of one core.
    static func measure(_ label: String, seconds: Double) async {
        let c0 = cpuSeconds(), w0 = Date()
        try? await Task.sleep(for: .seconds(seconds))
        let cpu = (cpuSeconds() - c0) / Date().timeIntervalSince(w0) * 100
        say(String(format: "MEASURE %@: CPU %.2f%% of one core over %.0f s, memory footprint %.1f MB", label, cpu, seconds, footprintMB()))
    }

    static func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    static func run(model: AppModel) async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-MurmuraJourney"), i + 1 < args.count else { return }
        FileManager.default.createFile(atPath: args[i + 1], contents: nil)
        log = FileHandle(forWritingAtPath: args[i + 1])
        model.start()
        model.volume = 0.25
        say("Outputs: " + model.outputs.devices.map(\.name).joined(separator: ", ") + "; default: \(model.outputs.systemDefaultName ?? "?")")

        await wait(3)
        await measure("idle, nothing playing (engine stopped: \(!model.audio.isRunning))", seconds: 10)

        // Journey 1: build a mix of five sounds, save it, switch with a fade.
        say("J1: new mix with five sounds")
        let id = model.newMix(undo: nil)
        for (s, v) in [("rain", 0.5), ("fire", 0.35), ("wind", 0.25), ("brown", 0.2), ("night", 0.3)] {
            model.setLevel(v, for: SoundID(rawValue: s), undo: nil)
        }
        model.rename(id, to: "Five sounds", undo: nil)
        model.saveNow()
        let saved = model.environment.store.load().0.mix(id: id)
        say("J1: saved \(saved?.name ?? "nothing") with \(saved?.activeSounds.count ?? 0) sounds")

        // Start-to-sound latency, cold (prepared loops deleted first) and warm.
        if let caches = try? FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: false) {
            try? FileManager.default.removeItem(at: caches.appendingPathComponent("Loops"))
        }
        let start = Date()
        model.play()
        var firstSound: Double?
        while Date().timeIntervalSince(start) < 3 {
            if model.audio.renderedMaster > 0 { firstSound = Date().timeIntervalSince(start); break }
            try? await Task.sleep(for: .milliseconds(1))
        }
        say(String(format: "J1: play → first audible sample in %.0f ms (cold: loops prepared now); voices %@", (firstSound ?? -1) * 1000,
                   model.audio.activeVoiceIDs.map(\.rawValue).sorted().joined(separator: ",")))
        while model.audio.activeVoiceIDs.count < 5 && Date().timeIntervalSince(start) < 10 {
            try? await Task.sleep(for: .milliseconds(5))
        }
        say(String(format: "J1: all five sounds playing %.0f ms after Play (cold: four loops decoded and prepared)", Date().timeIntervalSince(start) * 1000))
        await wait(4)
        model.select(BuiltInMixes.all[1].id)
        say("J1: switched to \(model.current.name)")
        for _ in 0..<4 {
            await wait(1)
            let lv = ["rain", "train", "fire", "wind"].map { "\($0)=" + String(format: "%.2f", model.audio.renderedLevel(SoundID(rawValue: $0)) ?? 0) }
            say("J1: crossfading " + lv.joined(separator: " "))
        }
        model.select(id)
        await wait(3.5)
        say("J1: back to \(model.current.name); voices \(model.audio.activeVoiceIDs.map(\.rawValue).sorted().joined(separator: ","))")
        model.pause()
        await wait(2.5)
        say("J1: paused; engine running \(model.audio.isRunning)")
        let warm = Date()
        model.play()
        firstSound = nil
        while Date().timeIntervalSince(warm) < 3 {
            if model.audio.renderedMaster > 0 { firstSound = Date().timeIntervalSince(warm); break }
            try? await Task.sleep(for: .milliseconds(1))
        }
        say(String(format: "J1: play again → first audible sample in %.0f ms (warm)", (firstSound ?? -1) * 1000))
        await wait(3)

        // Eight sounds with drift: the CPU and memory budget.
        model.drift = true
        let eight = model.newMix(undo: nil)
        for s in ["rain", "rainroof", "wind", "waves", "fire", "train", "cafe", "pink"] {
            model.setLevel(0.3, for: SoundID(rawValue: s), undo: nil)
        }
        _ = eight
        await wait(5)
        say("Eight sounds playing: voices \(model.audio.activeVoiceIDs.count), engine running \(model.audio.isRunning)")
        await measure("eight sounds playing with drift", seconds: 30)

        // Journey 4: change the output during playback, then sleep and wake.
        say("J4: outputs offered: " + model.outputs.devices.map(\.name).joined(separator: ", "))
        for device in model.outputs.devices {
            model.selectOutput(uid: device.uid)
            await wait(2)
            model.pause()
            await wait(2.5)
            let t = Date()
            model.play()
            var first: Double?
            while Date().timeIntervalSince(t) < 3 {
                if model.audio.renderedMaster > 0 { first = Date().timeIntervalSince(t); break }
                try? await Task.sleep(for: .milliseconds(1))
            }
            await wait(1)
            say(String(format: "J4: on %@, play → first audible sample in %.0f ms", device.name, (first ?? -1) * 1000))
            say("J4: output → \(device.name) (chosen, not following the default); playing \(model.isPlaying), engine running \(model.audio.isRunning), master \(model.audio.renderedMaster), start error \(model.audio.lastStartError.map(String.init) ?? "none"), notices \(model.notices.map(\.text))")
        }
        model.selectOutput(uid: nil)
        await wait(2)
        say("J4: output → system default; playing \(model.isPlaying), engine running \(model.audio.isRunning), master \(model.audio.renderedMaster), notices \(model.notices.map(\.text))")
        if !model.isPlaying { model.notices = []; model.play(); await wait(3) }
        model.willSleep()
        say("J4: will sleep → playing \(model.isPlaying), engine running \(model.audio.isRunning)")
        await wait(1)
        model.didWake()
        await wait(2.5)
        say("J4: did wake → playing \(model.isPlaying), engine running \(model.audio.isRunning), master \(model.audio.renderedMaster)")

        // Journey 3: a one-minute timer with its slow fade.
        model.select(id)
        await wait(3.5)
        model.startTimer(mode: .sleep, minutes: 1)
        say("J3: 1-minute fade-out timer started; fade begins at \(SessionTimer.format(60 - model.timer!.fadeDuration))")
        for k in 0..<32 {
            await wait(2)
            say(String(format: "J3: t=%2ds playing %@ master %.3f engine %@", (k + 1) * 2, model.isPlaying ? "yes" : "no ",
                       model.audio.renderedMaster, model.audio.isRunning ? "running" : "stopped"))
            if !model.isPlaying && !model.audio.isRunning { break }
        }
        await wait(2)
        await measure("after the timer stopped (engine running: \(model.audio.isRunning))", seconds: 10)
        say("DONE")
        try? log?.close()
        NSApp.terminate(nil)
    }
}
#endif
