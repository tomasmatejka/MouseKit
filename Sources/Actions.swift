import AppKit

/// Everything a gesture or a button can do. The raw value is what Settings stores.
enum Action: String, CaseIterable {
    case normalClick  // buttons only: the app gets the click as usual
    case none, back, forward, nextDesktop, previousDesktop, missionControl, appWindows, showDesktop
    case minimize, fullScreen, zoom, close

    var title: String {
        switch self {
        case .normalClick: "Normal click"
        case .none: "Do nothing"
        case .back: "Back"
        case .forward: "Forward"
        case .nextDesktop: "Next desktop"
        case .previousDesktop: "Previous desktop"
        case .missionControl: "Mission Control"
        case .appWindows: "Show app windows"
        case .showDesktop: "Show desktop"
        case .minimize: "Minimize window"
        case .fullScreen: "Toggle full screen"
        case .zoom: "Zoom window"
        case .close: "Close window"
        }
    }

    func run() {
        switch self {
        case .normalClick, .none: break
        case .back: swipe(4)
        case .forward: swipe(8)
        case .nextDesktop: pressArrow(124)
        case .previousDesktop: pressArrow(123)
        case .missionControl: pressArrow(126)
        case .appWindows: pressArrow(125)
        case .showDesktop: press(103, .maskSecondaryFn)  // F11
        case .minimize: minimizeWindow()
        case .fullScreen: toggleFullScreen()
        case .zoom: pressWindowButton(kAXZoomButtonAttribute, "AXZoomWindow")
        case .close: pressWindowButton(kAXCloseButtonAttribute, kAXPressAction)
        }
    }
}

extension Gesture {
    var title: String {
        switch self {
        case .left: "Drag left"
        case .right: "Drag right"
        case .up: "Drag up"
        case .down: "Drag down"
        case .rockLeft: "Click left"
        case .rockRight: "Click right"
        }
    }

    var hint: String { self == .rockRight ? "Hold the left button" : "Hold the right button" }

    var defaultAction: Action {
        switch self {
        case .left: .nextDesktop
        case .right: .previousDesktop
        case .up: .missionControl
        case .down: .minimize
        case .rockLeft: .fullScreen
        case .rockRight: .zoom
        }
    }
}

/// The numbers macOS gives the buttons, counted from 0.
enum ExtraButton {
    static let common = [2, 3, 4]

    static func title(_ button: Int) -> String { button == 2 ? "Middle button" : "Button \(button + 1)" }
    static func hint(_ button: Int) -> String {
        switch button {
        case 2: "Press the wheel"
        case 3: "Usually the rear side button"
        case 4: "Usually the front side button"
        default: "Extra button on your mouse"
        }
    }
    static func defaultAction(_ button: Int) -> Action {
        switch button {
        case 3: .back
        case 4: .forward
        default: .normalClick
        }
    }
}

// MARK: - Swipes

/// The swipe between pages that a trackpad sends. Unlike ⌘[ it works with every keyboard layout.
/// The fields have no public names: 55 event type, 110 kind of gesture, 115 direction, 132 phase.
private func swipe(_ direction: Int64) {
    for (phase, value) in [(Int64(1), direction), (4, 0)] {
        guard let e = CGEvent(source: nil) else { return }
        for (field, number) in [(UInt32(55), Int64(29)), (110, 16), (115, value), (132, phase)] {
            e.setIntegerValueField(CGEventField(rawValue: field)!, value: number)
        }
        e.post(tap: .cghidEventTap)
    }
}

// MARK: - Keystrokes

private func press(_ key: CGKeyCode, _ flags: CGEventFlags) {
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: key, keyDown: down)
        e?.flags = flags
        e?.post(tap: .cghidEventTap)
    }
}

/// Control + arrow, the Mission Control shortcuts. Sends the Control key itself too.
private func pressArrow(_ key: CGKeyCode) {
    let source = CGEventSource(stateID: .hidSystemState)
    func control(_ down: Bool) {
        let e = CGEvent(keyboardEventSource: source, virtualKey: 59, keyDown: down)
        e?.flags = down ? .maskControl : []
        e?.post(tap: .cghidEventTap)
    }
    control(true)
    press(key, [.maskControl, .maskSecondaryFn, .maskNumericPad])
    control(false)
}

// MARK: - Windows

private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

private func focusedWindow() -> AXUIElement? {
    guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 1)
    guard let window = attribute(app, kAXFocusedWindowAttribute) ?? attribute(app, kAXMainWindowAttribute)
    else { return nil }
    return (window as! AXUIElement)
}

private func minimizeWindow() {
    guard let window = focusedWindow() else { return }
    AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
}

private func toggleFullScreen() {
    guard let window = focusedWindow() else { return }
    let isFull = attribute(window, "AXFullScreen") as? Bool ?? false
    AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, !isFull as CFBoolean)
}

private func pressWindowButton(_ button: String, _ action: String) {
    guard let window = focusedWindow(), let element = attribute(window, button) else { return }
    AXUIElementPerformAction(element as! AXUIElement, action as CFString)
}
