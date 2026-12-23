import Foundation
import MurmuraCore

/// Small settings, in UserDefaults. The mixes live in their own file (LibraryStore).
@MainActor
struct Preferences {
    let defaults: UserDefaults

    private enum Key {
        static let volume = "volume"
        static let drift = "drift"
        static let pauseForMicrophone = "pauseForMicrophone"
        static let resumeOnLaunch = "resumeOnLaunch"
        static let outputUID = "outputDeviceUID"
        static let outputName = "outputDeviceName"
        static let shortcut = "playPauseShortcut"
        static let textSize = "textSize"
        static let wasPlaying = "wasPlaying"
        static let timerMode = "timerMode"
        static let timerMinutes = "timerMinutes"
    }

    var volume: Double {
        get { defaults.object(forKey: Key.volume) as? Double ?? 0.8 }
        nonmutating set { defaults.set(min(1, max(0, newValue)), forKey: Key.volume) }
    }

    var drift: Bool {
        get { defaults.bool(forKey: Key.drift) }
        nonmutating set { defaults.set(newValue, forKey: Key.drift) }
    }

    var pauseForMicrophone: Bool {
        get { defaults.bool(forKey: Key.pauseForMicrophone) }
        nonmutating set { defaults.set(newValue, forKey: Key.pauseForMicrophone) }
    }

    var resumeOnLaunch: Bool {
        get { defaults.bool(forKey: Key.resumeOnLaunch) }
        nonmutating set { defaults.set(newValue, forKey: Key.resumeOnLaunch) }
    }

    /// nil follows the system's default output.
    var outputUID: String? {
        get { defaults.string(forKey: Key.outputUID) }
        nonmutating set { defaults.set(newValue, forKey: Key.outputUID) }
    }

    var outputName: String? {
        get { defaults.string(forKey: Key.outputName) }
        nonmutating set { defaults.set(newValue, forKey: Key.outputName) }
    }

    /// nil when the person cleared it.
    var shortcut: KeyCombo? {
        get {
            guard let data = defaults.data(forKey: Key.shortcut) else { return .defaultPlayPause }
            if data.isEmpty { return nil }
            return (try? JSONDecoder().decode(KeyCombo.self, from: data)) ?? .defaultPlayPause
        }
        nonmutating set {
            defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: Key.shortcut)
        }
    }

    var textSize: TextSize {
        get { TextSize(rawValue: defaults.string(forKey: Key.textSize) ?? "") ?? .standard }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Key.textSize) }
    }

    var wasPlaying: Bool {
        get { defaults.bool(forKey: Key.wasPlaying) }
        nonmutating set { defaults.set(newValue, forKey: Key.wasPlaying) }
    }

    var timerMode: SessionTimer.Mode {
        get { SessionTimer.Mode(rawValue: defaults.string(forKey: Key.timerMode) ?? "") ?? .sleep }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Key.timerMode) }
    }

    var timerMinutes: Int {
        get { let v = defaults.integer(forKey: Key.timerMinutes); return v > 0 ? v : 45 }
        nonmutating set { defaults.set(newValue, forKey: Key.timerMinutes) }
    }
}
