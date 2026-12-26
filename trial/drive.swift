// Operates a running app without the mouse: lists its windows and controls, and presses one.
//
//     swiftc drive.swift -o drive
//     drive <pid>                       # windows with their ids and frames, then every control
//     drive <pid> press "Settings…"     # presses the control with that title, label or value
//
// A menu bar app's icon comes first, so pressing it opens the panel. Pressing goes through
// Accessibility, as VoiceOver does, so whatever runs this needs that permission. It's no proof that
// a click works.

import AppKit
import ApplicationServices

let arguments = CommandLine.arguments
guard arguments.count == 2 || arguments.count == 4 && arguments[2] == "press", let pid = pid_t(arguments[1]) else {
    fatalError("Usage: drive <pid> [press <title>]")
}
guard AXIsProcessTrusted() else {
    fatalError("Allow this terminal in System Settings, Privacy & Security, Accessibility")
}
let wanted = arguments.count == 4 ? arguments[3] : nil
let app = AXUIElementCreateApplication(pid)

func value(_ name: String, of element: AXUIElement) -> AnyObject? {
    var value: AnyObject?
    AXUIElementCopyAttributeValue(element, name as CFString, &value)
    return value
}

func visit(_ element: AXUIElement, depth: Int) {
    let role = value(kAXRoleAttribute, of: element) as? String ?? "?"
    let names = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute]
        .compactMap { value($0, of: element).map { "\($0)" } }
        .filter { !$0.isEmpty }
    if let wanted {
        var actions: CFArray?
        AXUIElementCopyActionNames(element, &actions)
        if names.contains(wanted), (actions as? [String])?.contains(kAXPressAction) == true {
            let result = AXUIElementPerformAction(element, kAXPressAction as CFString)
            print(result == .success ? "Pressed \(role) \"\(wanted)\"" : "\(role) \"\(wanted)\" refused: \(result.rawValue)")
            exit(result == .success ? 0 : 1)
        }
    } else {
        print(String(repeating: "  ", count: depth) + role, names.map { "\"\($0)\"" }.joined(separator: " "))
    }
    for child in value(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? [] where depth < 20 {
        visit(child, depth: depth + 1)
    }
}

if wanted == nil {
    let windows = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
    for window in windows where window[kCGWindowOwnerPID as String] as? pid_t == pid && window[kCGWindowIsOnscreen as String] as? Bool == true {
        let frame = CGRect(dictionaryRepresentation: window[kCGWindowBounds as String] as! CFDictionary)!
        print("Window \(window[kCGWindowNumber as String]!), \(Int(frame.minX)),\(Int(frame.minY)),\(Int(frame.width)),\(Int(frame.height))")
    }
}
if let menuBar = value("AXExtrasMenuBar", of: app) {
    visit(menuBar as! AXUIElement, depth: 0)
}
for window in value(kAXWindowsAttribute, of: app) as? [AXUIElement] ?? [] {
    visit(window, depth: 0)
}
if let wanted {
    print("Nothing called \"\(wanted)\" can be pressed")
    exit(1)
}
