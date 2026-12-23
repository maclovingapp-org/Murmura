import ServiceManagement

/// Open at login, through SMAppService. Off until the person turns it on.
@MainActor
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// macOS asks the person to approve it in System Settings › General › Login Items.
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    /// Returns a message for the person when it didn't work.
    static func set(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return on ? "Murmura couldn't add itself to your login items. You can add it in System Settings › General › Login Items."
                : "Murmura couldn't remove itself from your login items. You can remove it in System Settings › General › Login Items."
        }
    }

    static func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}
