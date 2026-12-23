import AppIntents
import MurmuraCore

/// A mix, for Shortcuts.
struct MixEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Mix"
    static let defaultQuery = MixQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct MixQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [String]) async throws -> [MixEntity] {
        AppModel.shared.mixes.filter { identifiers.contains($0.id) }.map { MixEntity(id: $0.id, name: $0.name) }
    }

    @MainActor
    func suggestedEntities() async throws -> [MixEntity] {
        AppModel.shared.mixes.map { MixEntity(id: $0.id, name: $0.name) }
    }
}

enum TimerModeChoice: String, AppEnum {
    case fadeOut, focus

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Timer"
    static let caseDisplayRepresentations: [TimerModeChoice: DisplayRepresentation] = [
        .fadeOut: "Fade out and stop",
        .focus: "Focus period",
    ]

    var mode: SessionTimer.Mode { self == .fadeOut ? .sleep : .focus }
}

enum IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    case silent(String)
    var localizedStringResource: LocalizedStringResource {
        switch self { case let .silent(name): "\(name) has no sounds turned up." }
    }
}

struct PlayMixIntent: AppIntent {
    static let title: LocalizedStringResource = "Play Mix"
    static let description = IntentDescription("Plays a Murmura mix, fading it in. Without a mix, plays the current one.")
    static let openAppWhenRun = false

    @Parameter(title: "Mix") var mix: MixEntity?

    static var parameterSummary: some ParameterSummary { Summary("Play \(\.$mix)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        if let mix { model.select(mix.id) }
        guard !model.current.isSilent else { throw IntentFailure.silent(model.current.name) }
        model.play()
        return .result(dialog: "Playing \(model.current.name).")
    }
}

struct StopPlaybackIntent: AppIntent {
    static let title: LocalizedStringResource = "Stop Murmura"
    static let description = IntentDescription("Fades Murmura out and stops.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.pause()
        return .result()
    }
}

struct SetTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Murmura Timer"
    static let description = IntentDescription("Plays for a number of minutes, then stops: with a slow fade, or at the end of a focus period.")
    static let openAppWhenRun = false

    @Parameter(title: "Minutes", default: 45, inclusiveRange: (1, 720)) var minutes: Int
    @Parameter(title: "Kind", default: .fadeOut) var kind: TimerModeChoice

    static var parameterSummary: some ParameterSummary { Summary("Stop Murmura after \(\.$minutes) minutes (\(\.$kind))") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        AppModel.shared.startTimer(mode: kind.mode, minutes: minutes)
        return .result(dialog: "Murmura stops in \(SessionTimer.spoken(Double(minutes) * 60)).")
    }
}

struct MurmuraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: PlayMixIntent(), phrases: ["Play \(\.$mix) in \(.applicationName)", "Play \(.applicationName)"],
                    shortTitle: "Play Mix", systemImageName: "play")
        AppShortcut(intent: StopPlaybackIntent(), phrases: ["Stop \(.applicationName)"],
                    shortTitle: "Stop", systemImageName: "stop")
        AppShortcut(intent: SetTimerIntent(), phrases: ["Set a \(.applicationName) timer"],
                    shortTitle: "Set Timer", systemImageName: "timer")
    }
}
