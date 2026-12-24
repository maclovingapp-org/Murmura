import Foundation

/// The timer: stop after a set time with a slow fade (sleep), or run for a focus period and stop.
/// It counts listening time: pausing playback pauses the timer.
public struct SessionTimer: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, CaseIterable, Sendable {
        /// Fades out slowly over the last part of the time, then stops.
        case sleep
        /// Plays for the whole period, then stops with an ordinary fade.
        case focus

        public var title: String {
            switch self {
            case .sleep: "Fade out"
            case .focus: "Focus period"
            }
        }
    }

    public enum State: Codable, Equatable, Sendable {
        case running(endsAt: Date)
        case paused(remaining: TimeInterval)
    }

    public var mode: Mode
    public var duration: TimeInterval
    public var state: State

    public static let presetMinutes = [15, 25, 45, 60, 90]
    public static let minimum: TimeInterval = 60
    public static let maximum: TimeInterval = 12 * 3600

    public init(mode: Mode, duration: TimeInterval, start: Date = Date(), running: Bool = true) {
        self.mode = mode
        self.duration = min(Self.maximum, max(Self.minimum, duration))
        state = running ? .running(endsAt: start.addingTimeInterval(self.duration)) : .paused(remaining: self.duration)
    }

    /// The fade at the end: slow for sleep (a fifth of the time, between 8 seconds and 2 minutes),
    /// the ordinary stop fade for a focus period.
    public var fadeDuration: TimeInterval {
        switch mode {
        case .sleep: Self.sleepFade(for: duration)
        case .focus: Fades.stop
        }
    }

    public static func sleepFade(for duration: TimeInterval) -> TimeInterval {
        min(120, max(8, duration / 5))
    }

    public func remaining(at now: Date = Date()) -> TimeInterval {
        switch state {
        case let .running(endsAt): max(0, endsAt.timeIntervalSince(now))
        case let .paused(remaining): remaining
        }
    }

    public var isRunning: Bool {
        if case .running = state { return true }
        return false
    }

    /// When the closing fade begins (nil while paused).
    public var fadeStart: Date? {
        guard case let .running(endsAt) = state else { return nil }
        return endsAt.addingTimeInterval(-fadeDuration)
    }

    /// Seconds of the closing fade still to go, or nil when it hasn't begun.
    public func fadeRemaining(at now: Date = Date()) -> TimeInterval? {
        guard let fadeStart, let endsAt, now >= fadeStart else { return nil }
        return max(0, endsAt.timeIntervalSince(now))
    }

    public var endsAt: Date? {
        guard case let .running(endsAt) = state else { return nil }
        return endsAt
    }

    public mutating func pause(at now: Date = Date()) {
        guard case .running = state else { return }
        state = .paused(remaining: remaining(at: now))
    }

    public mutating func resume(at now: Date = Date()) {
        guard case let .paused(remaining) = state else { return }
        // If the fade had begun, start it again from its beginning rather than mid-way.
        let r = remaining < fadeDuration ? min(fadeDuration, duration) : remaining
        state = .running(endsAt: now.addingTimeInterval(r))
    }

    /// "25:00", "4:05", "1:30:00".
    public static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%d:%02d", m, sec)
    }

    /// "25 minutes", "1 minute", "1 hour 30 minutes" for VoiceOver and menus.
    public static func spoken(_ seconds: TimeInterval) -> String {
        let total = Int((seconds / 60).rounded(.up))
        let h = total / 60, m = total % 60
        func unit(_ n: Int, _ one: String) -> String { "\(n) \(one)\(n == 1 ? "" : "s")" }
        if h > 0 && m > 0 { return "\(unit(h, "hour")) \(unit(m, "minute"))" }
        if h > 0 { return unit(h, "hour") }
        return unit(max(m, 1), "minute")
    }
}

/// A global keyboard shortcut. The app turns it into a Carbon hot key; this is just the value.
public struct KeyCombo: Codable, Equatable, Hashable, Sendable {
    public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let control = Modifiers(rawValue: 1 << 0)
        public static let option = Modifiers(rawValue: 1 << 1)
        public static let shift = Modifiers(rawValue: 1 << 2)
        public static let command = Modifiers(rawValue: 1 << 3)
    }

    /// Virtual key code (kVK_…).
    public var keyCode: UInt32
    public var modifiers: Modifiers
    /// The key's label as typed when it was recorded ("M", "F5", "Space").
    public var key: String

    public init(keyCode: UInt32, modifiers: Modifiers, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    /// ⌃⌥⌘M: the default play and pause shortcut.
    public static let defaultPlayPause = KeyCombo(keyCode: 46, modifiers: [.control, .option, .command], key: "M")

    /// A global shortcut needs at least one of ⌘, ⌥ or ⌃, or it would swallow ordinary typing.
    public var isUsable: Bool { !modifiers.intersection([.command, .option, .control]).isEmpty }

    /// In the order macOS menus use: ⌃⌥⇧⌘.
    public var display: String {
        var s = ""
        if modifiers.contains(.control) { s += "⌃" }
        if modifiers.contains(.option) { s += "⌥" }
        if modifiers.contains(.shift) { s += "⇧" }
        if modifiers.contains(.command) { s += "⌘" }
        return s + key
    }

    public var spoken: String {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("Control") }
        if modifiers.contains(.option) { parts.append("Option") }
        if modifiers.contains(.shift) { parts.append("Shift") }
        if modifiers.contains(.command) { parts.append("Command") }
        parts.append(key)
        return parts.joined(separator: " ")
    }
}
