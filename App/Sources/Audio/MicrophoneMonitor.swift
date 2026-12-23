import CoreAudio
import Foundation
import Observation

/// Knows whether another app is using a microphone, from Core Audio's device state only.
/// Murmura never opens the microphone, so no permission is involved and nothing is recorded.
///
/// It asks each audio process whether it is running input (`kAudioProcessPropertyIsRunningInput`), which tells
/// a call in another app apart from Murmura's own playback on a headset. It reacts to Core Audio notifications.
@MainActor @Observable
final class MicrophoneMonitor {
    private(set) var isInUse = false
    @ObservationIgnored var onChange: ((Bool) -> Void)?
    @ObservationIgnored private var watched: Set<AudioObjectID> = []
    @ObservationIgnored private var block: AudioObjectPropertyListenerBlock?
    @ObservationIgnored private var running = false

    func start() {
        guard !running else { return }
        running = true
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.update() }
        }
        self.block = block
        var listAddress = OutputDevices.address(kAudioHardwarePropertyProcessObjectList)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &listAddress, .main, block)
        update()
    }

    func stop() {
        guard running, let block else { return }
        running = false
        var listAddress = OutputDevices.address(kAudioHardwarePropertyProcessObjectList)
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &listAddress, .main, block)
        for process in watched {
            var address = OutputDevices.address(kAudioProcessPropertyIsRunningInput)
            AudioObjectRemovePropertyListenerBlock(process, &address, .main, block)
        }
        watched = []
        if isInUse { isInUse = false; onChange?(false) }
    }

    private func update() {
        guard running, let block else { return }
        let processes = Set(Self.processObjects())
        for process in processes.subtracting(watched) {
            var address = OutputDevices.address(kAudioProcessPropertyIsRunningInput)
            AudioObjectAddPropertyListenerBlock(process, &address, .main, block)
        }
        watched = processes
        let me = getpid()
        let inUse = processes.contains { Self.pid($0) != me && Self.isRunningInput($0) }
        if inUse != isInUse {
            isInUse = inUse
            onChange?(inUse)
        }
    }

    nonisolated static func processObjects() -> [AudioObjectID] {
        var address = OutputDevices.address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    nonisolated static func isRunningInput(_ process: AudioObjectID) -> Bool {
        var address = OutputDevices.address(kAudioProcessPropertyIsRunningInput)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(process, &address, 0, nil, &size, &value) == noErr && value != 0
    }

    nonisolated static func pid(_ process: AudioObjectID) -> pid_t {
        var address = OutputDevices.address(kAudioProcessPropertyPID)
        var value: pid_t = 0
        var size = UInt32(MemoryLayout<pid_t>.size)
        _ = AudioObjectGetPropertyData(process, &address, 0, nil, &size, &value)
        return value
    }
}
