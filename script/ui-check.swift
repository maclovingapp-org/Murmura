// Drives the running Murmura (Debug, fixtures) through the keyboard and accessibility checks that need a screen:
// journey 5 (keyboard and VoiceOver's view of the mixer), Space, the global shortcut, the media key, real window
// captures. Run it only while holding the shared screen lock:
//   swift script/ui-check.swift <Murmura.app> <output folder>
import AppKit
import ApplicationServices

let args = CommandLine.arguments
let appURL = URL(fileURLWithPath: args[1])
let out = URL(fileURLWithPath: args[2])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
var report: [String] = []
func say(_ s: String) { print(s); report.append(s) }
func pause(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

// MARK: AX helpers
func attr(_ e: AXUIElement, _ name: String) -> AnyObject? {
    var v: AnyObject?
    return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
}
func str(_ e: AXUIElement, _ name: String) -> String { (attr(e, name) as? String) ?? "" }
func children(_ e: AXUIElement) -> [AXUIElement] { (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }
func all(_ e: AXUIElement, depth: Int = 0) -> [AXUIElement] {
    guard depth < 40 else { return [] }
    return [e] + children(e).flatMap { all($0, depth: depth + 1) }
}
func label(_ e: AXUIElement) -> String {
    let parts = [str(e, kAXDescriptionAttribute), str(e, kAXTitleAttribute)].filter { !$0.isEmpty }
    return parts.first ?? ""
}
func value(_ e: AXUIElement) -> String {
    if let v = attr(e, kAXValueAttribute) { return "\(v)" }
    return ""
}

// MARK: events
let src = CGEventSource(stateID: .hidSystemState)
func key(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down)!
        e.flags = flags
        e.post(tap: .cghidEventTap)
        pause(0.05)
    }
}
func mediaPlayKey() {
    // NX_KEYTYPE_PLAY = 16, sent as a system-defined event (subtype 8), down then up.
    for (state, flags) in [(0xA, 0xA00), (0xB, 0xB00)] {
        let data1 = (16 << 16) | (state << 8)
        let ev = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(flags)),
                                    timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: data1, data2: -1)
        ev?.cgEvent?.post(tap: .cghidEventTap)
        pause(0.1)
    }
}

// MARK: launch
let config = NSWorkspace.OpenConfiguration()
config.arguments = ["-MurmuraFixtures"]
config.activates = true
config.createsNewApplicationInstance = true
var launched: NSRunningApplication?
NSWorkspace.shared.openApplication(at: appURL, configuration: config) { app, _ in launched = app }
for _ in 0..<100 where launched == nil { pause(0.1) }
guard let app = launched else { say("FAIL: could not launch"); exit(1) }
pause(4)
let ax = AXUIElementCreateApplication(app.processIdentifier)

func windows() -> [AXUIElement] { (attr(ax, kAXWindowsAttribute) as? [AXUIElement]) ?? [] }
func windowTitles() -> [String] { windows().map { str($0, kAXTitleAttribute) } }
say("Windows at first launch: \(windowTitles())")

func cgWindowIDs() -> [(Int, String, CGRect)] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { w in
        guard (w[kCGWindowOwnerPID as String] as? Int32) == app.processIdentifier,
              let id = w[kCGWindowNumber as String] as? Int, (w[kCGWindowLayer as String] as? Int) == 0 else { return nil }
        let b = w[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
        return (id, w[kCGWindowName as String] as? String ?? "", CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0))
    }
}
func capture(_ name: String) {
    for (i, w) in cgWindowIDs().enumerated() {
        let file = out.appendingPathComponent("\(name)\(i == 0 ? "" : "-\(i)").png").path
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-o", "-l\(w.0)", file]
        try? p.run(); p.waitUntilExit()
        say("captured \(name) window \(w.1.isEmpty ? "(untitled)" : w.1) \(Int(w.2.width))×\(Int(w.2.height))")
    }
}

// First run: the onboarding shows over the mixer.
capture("real-first-launch")
if windowTitles().contains(where: { $0.contains("Welcome") }) || windows().count > 1 {
    say("Onboarding is showing on first launch; pressing Esc to skip")
    app.activate()
    key(53) // Escape
    pause(1.5)
    say("Windows after Esc: \(windowTitles())")
}

// MARK: journey 5: VoiceOver's view of the mixer
app.activate()
pause(1)
say("Frontmost is Murmura: \(NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier)")
guard let mixer = windows().first(where: { str($0, kAXTitleAttribute) == "Murmura" }) ?? windows().first else { say("FAIL: no mixer window"); exit(1) }
let elements = all(mixer)
let sliders = elements.filter { str($0, kAXRoleAttribute) == kAXSliderRole as String }
say("Sliders VoiceOver finds: \(sliders.count)")
for s in sliders { say("  slider \"\(label(s))\" value \"\(value(s))\"") }
let buttons = elements.filter { str($0, kAXRoleAttribute) == kAXButtonRole as String }
say("Buttons with labels: " + buttons.map { "\"\(label($0))\"" }.filter { $0 != "\"\"" }.joined(separator: ", "))
let unlabeled = buttons.filter { label($0).isEmpty }
say("Buttons without a label: \(unlabeled.count) " + unlabeled.map { "[\(str($0, kAXSubroleAttribute)) help=\(str($0, kAXHelpAttribute)) id=\(str($0, "AXIdentifier"))]" }.joined(separator: " "))
let others = elements.filter { ["AXMenuButton", "AXCheckBox", "AXPopUpButton"].contains(str($0, kAXRoleAttribute)) }
say("Menus and switches: " + others.map { "\(str($0, kAXRoleAttribute)):\"\(label($0))\" value \(value($0))" }.joined(separator: ", "))
if CommandLine.arguments.contains("--ax-only") { app.terminate(); pause(1); print("UI-CHECK DONE"); exit(0) }
let headings = elements.filter { str($0, kAXRoleAttribute) == "AXHeading" || str($0, "AXSubrole") == "AXHeading" }.map(label)
say("Headings: \(headings)")

// MARK: keyboard: arrows on a band, Space, Tab order
// Real keyboard focus: Tab from the window's start to the first band, then arrows.
if let rain = sliders.first(where: { label($0) == "Rain" }) {
    let start = value(rain)
    for _ in 0..<10 { key(48); pause(0.12) }
    let focused = attr(ax, kAXFocusedUIElementAttribute).map { label($0 as! AXUIElement) } ?? "?"
    key(124); key(124); pause(0.5)
    let afterRight = value(rain)
    key(123, .maskAlternate); pause(0.5)
    say("Tab ×10 lands on \"\(focused)\"; Rain \(start) → Right ×2 → \(afterRight) → Option-Left → \(value(rain))")
    key(115); pause(0.3); say("Home → Rain \(value(rain))")
    key(119); pause(0.3); say("End → Rain \(value(rain))")
    key(123); key(123); pause(0.3)
    for _ in 0..<8 { key(124); pause(0.05) }
    pause(0.4)
}
if let rain = sliders.first(where: { label($0) == "Rain" }), !CommandLine.arguments.contains("--keys-only") {
    AXUIElementSetAttributeValue(rain, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    pause(0.5)
    let before = value(rain)
    key(124); key(124) // right arrow ×2
    pause(0.5)
    let after = value(rain)
    key(123, .maskAlternate) // option-left: 1%
    pause(0.5)
    say("Keyboard on the Rain band: \(before) → two Right arrows → \(after) → Option-Left → \(value(rain))")
    _ = AXUIElementPerformAction(rain, kAXDecrementAction as CFString)
    pause(0.4)
    say("VoiceOver decrement on Rain → \(value(rain))")
}
func playLabel() -> String {
    all(mixer).first { str($0, kAXRoleAttribute) == kAXButtonRole as String && ["Play", "Pause"].contains(label($0)) }.map(label) ?? "?"
}
say("Play button before Space: \(playLabel())")
key(49) // Space
pause(1.5)
say("After Space: \(playLabel())")
capture("real-mixer-playing")
key(49)
pause(2.5)
say("After Space again: \(playLabel())")
if CommandLine.arguments.contains("--keys-only") {
    key(30, .maskCommand); pause(1.5) // ⌘]
    let title = all(mixer).first { str($0, kAXRoleAttribute) == "AXHeading" && !["Mixes", "Your mixes", "Weather"].contains(label($0)) }.map(label) ?? "?"
    say("⌘] → current mix heading \"\(title)\"")
    if let vol = all(mixer).first(where: { str($0, kAXRoleAttribute) == kAXSliderRole as String && label($0) == "Volume" }) {
        let v0 = value(vol); key(126, .maskCommand); pause(0.5); say("⌘↑ → volume \(v0) → \(value(vol))")
    }
    app.terminate(); pause(1)
    try? report.joined(separator: "\n").write(to: out.appendingPathComponent("ui-check.txt"), atomically: true, encoding: .utf8)
    print("UI-CHECK DONE"); exit(0)
}

var tabOrder: [String] = []
for _ in 0..<30 {
    key(48) // Tab
    pause(0.15)
    if let f = attr(ax, kAXFocusedUIElementAttribute) {
        let e = f as! AXUIElement
        tabOrder.append("\(str(e, kAXRoleAttribute).replacingOccurrences(of: "AX", with: "")):\(label(e))")
    }
}
say("Tab order (30 presses): " + tabOrder.joined(separator: " → "))

// MARK: the global shortcut and the media key, from another app
let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
finder?.activate()
pause(1)
say("Frontmost now: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")")
key(46, [.maskControl, .maskAlternate, .maskCommand]) // ⌃⌥⌘M
pause(1.5)
say("After ⌃⌥⌘M from Finder: \(playLabel())")
mediaPlayKey()
pause(2.5)
say("After the keyboard's play key: \(playLabel())")
mediaPlayKey()
pause(1.5)
say("After the play key again: \(playLabel())")
key(46, [.maskControl, .maskAlternate, .maskCommand])
pause(2.5)
say("After ⌃⌥⌘M again: \(playLabel())")

// MARK: windows: settings, smallest size, menu bar panel
app.activate()
pause(0.8)
key(43, .maskCommand) // ⌘,
pause(1.5)
capture("real-settings-and-mixer")
key(13, .maskCommand) // ⌘W closes Settings
pause(0.8)
if let w = windows().first(where: { str($0, kAXTitleAttribute) == "Murmura" }) {
    var size = CGSize(width: 300, height: 300)
    AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
    pause(1)
    if let v = attr(w, kAXSizeAttribute) { var s = CGSize.zero; AXValueGetValue(v as! AXValue, .cgSize, &s); say("Asked for 300×300; the window stops at \(Int(s.width))×\(Int(s.height))") }
    capture("real-mixer-smallest")
    size = CGSize(width: 900, height: 880)
    AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
}
if let extras = attr(ax, "AXExtrasMenuBar") {
    let items = children(extras as! AXUIElement)
    say("Menu bar items: \(items.map(label))")
    if let item = items.first {
        AXUIElementPerformAction(item, kAXPressAction as CFString)
        pause(1.5)
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        for w in list where (w[kCGWindowOwnerPID as String] as? Int32) == app.processIdentifier && (w[kCGWindowLayer as String] as? Int ?? 0) > 0 {
            if let id = w[kCGWindowNumber as String] as? Int, let b = w[kCGWindowBounds as String] as? [String: CGFloat], (b["Height"] ?? 0) > 100 {
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                p.arguments = ["-x", "-o", "-l\(id)", out.appendingPathComponent("real-menu-bar-panel.png").path]
                try? p.run(); p.waitUntilExit()
                say("captured the menu bar panel \(Int(b["Width"] ?? 0))×\(Int(b["Height"] ?? 0))")
            }
        }
        key(53)
    }
}
pause(0.5)
app.terminate()
pause(2)
try? report.joined(separator: "\n").write(to: out.appendingPathComponent("ui-check.txt"), atomically: true, encoding: .utf8)
print("UI-CHECK DONE")
