import AppKit
import Carbon.HIToolbox
import MurmuraCore

/// One global shortcut (play and pause), registered with the Carbon hot key API. It needs no permission:
/// unlike a keyboard monitor it only ever sees its own key combination.
@MainActor
final class HotKey {
    static let shared = HotKey()

    private var ref: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    fileprivate var action: (() -> Void)?

    /// Registers `combo` (nil unregisters). Returns false when macOS refuses it (another app owns it).
    @discardableResult
    func register(_ combo: KeyCombo?, action: @escaping () -> Void) -> Bool {
        unregister()
        self.action = action
        guard let combo, combo.isUsable else { return true }
        installHandlerIfNeeded()
        var mods: UInt32 = 0
        if combo.modifiers.contains(.command) { mods |= UInt32(cmdKey) }
        if combo.modifiers.contains(.option) { mods |= UInt32(optionKey) }
        if combo.modifiers.contains(.control) { mods |= UInt32(controlKey) }
        if combo.modifiers.contains(.shift) { mods |= UInt32(shiftKey) }
        let id = EventHotKeyID(signature: OSType(0x4D52_4D52), id: 1) // 'MRMR'
        let status = RegisterEventHotKey(combo.keyCode, mods, id, GetApplicationEventTarget(), 0, &ref)
        return status == noErr
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), hotKeyHandler, 1, &spec, nil, &handlerRef)
    }
}

nonisolated private func hotKeyHandler(_: EventHandlerCallRef?, _: EventRef?, _: UnsafeMutableRawPointer?) -> OSStatus {
    // Carbon calls this on the main thread.
    MainActor.assumeIsolated { HotKey.shared.action?() }
    return noErr
}

extension KeyCombo {
    /// Builds a combo from a key press (the shortcut recorder).
    @MainActor init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var mods: Modifiers = []
        if flags.contains(.command) { mods.insert(.command) }
        if flags.contains(.option) { mods.insert(.option) }
        if flags.contains(.control) { mods.insert(.control) }
        if flags.contains(.shift) { mods.insert(.shift) }
        let code = UInt32(event.keyCode)
        let label = KeyCombo.label(keyCode: code, characters: event.charactersIgnoringModifiers)
        guard !label.isEmpty else { return nil }
        self.init(keyCode: code, modifiers: mods, key: label)
    }

    static func label(keyCode: UInt32, characters: String?) -> String {
        let named: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7",
            kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13",
            kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19",
        ]
        if let name = named[Int(keyCode)] { return name }
        if keyCode == UInt32(kVK_Escape) { return "" }
        return (characters ?? "").uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
