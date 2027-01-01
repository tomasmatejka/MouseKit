import AppKit
import IOKit.hidsystem

// MARK: - Pointer acceleration

let accelerationKey = "HIDMouseAcceleration"
let accelerationOff = -1
let hidClient = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)

/// The value macOS would use itself, from the tracking speed in System Settings.
func systemAcceleration() -> Int {
    let speed = UserDefaults.standard.object(forKey: "com.apple.mouse.scaling") as? Double ?? 1
    return speed < 0 ? accelerationOff : Int(speed * 65536)
}

/// Mice only: a trackpad has its own acceleration type and is skipped.
func setMouseAcceleration(_ value: Int) {
    let services = IOHIDEventSystemClientCopyServices(hidClient) as? [IOHIDServiceClient] ?? []
    for s in services where IOHIDServiceClientConformsTo(s, 1, 2) != 0 {
        guard IOHIDServiceClientCopyProperty(s, "HIDPointerAccelerationType" as CFString) as? String == accelerationKey,
              IOHIDServiceClientCopyProperty(s, accelerationKey as CFString) as? Int != value else { continue }
        _ = IOHIDServiceClientSetProperty(s, accelerationKey as CFString, value as CFNumber)
    }
}

// MARK: - App

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private lazy var settingsWindow = makeSettingsWindow()
    // Accessibility calls wait for other apps, so they must not run in the event tap's thread.
    private let actionQueue = DispatchQueue(label: "actions", qos: .userInteractive)
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var recognizer = GestureRecognizer()
    private var extraButtons = ExtraButtons()
    private var withheldPress: CGEvent?
    private let glide = Glide()
    private var pointerWasLinear = false

    func applicationDidFinishLaunching(_: Notification) {
        Pref.registerDefaults()
        statusItem.button?.image = menuBarIcon()
        statusItem.menu = NSMenu()
        statusItem.menu?.delegate = self
        NSApp.mainMenu = keyboardMenu()

        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue()
        if !AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary) { showSettings() }

        // Polling covers everything that has no single notification: the permission being granted or
        // taken away, a mouse plugged in, and macOS resetting the acceleration after sleep.
        refresh()
        let timer = Timer(timeInterval: 3, repeats: true) { [unowned self] _ in refresh() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [unowned self] _ in
            refresh()
        }
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        showSettings()  // opening the app again from Finder or Spotlight
        return false
    }

    func applicationWillTerminate(_: Notification) {
        if pointerWasLinear { setMouseAcceleration(systemAcceleration()) }
    }

    private func refresh() {
        let enabled = Pref.isOn(Pref.enabled)
        statusItem.button?.appearsDisabled = !enabled
        applyPointer()
        // A live tap without the permission can block the mouse, so it is removed at once.
        if enabled, AXIsProcessTrusted() { startTap() } else { stopTap() }
    }

    private func applyPointer() {
        let linear = Pref.isOn(Pref.enabled) && Pref.isOn(Pref.linearPointer)
        if linear {
            setMouseAcceleration(accelerationOff)
        } else if pointerWasLinear {
            setMouseAcceleration(systemAcceleration())
        }
        pointerWasLinear = linear
    }

    // MARK: Mouse events

    private func startTap() {
        guard tap == nil else { return }
        let types: [CGEventType] = [.scrollWheel, .leftMouseDown, .leftMouseUp, .leftMouseDragged,
                                    .rightMouseDown, .rightMouseUp, .rightMouseDragged,
                                    .otherMouseDown, .otherMouseUp, .otherMouseDragged]
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: types.reduce(0) { $0 | 1 << $1.rawValue },
            callback: { proxy, type, event, _ in app.handle(proxy, type, event) },
            userInfo: nil) else { return }
        let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        (tap, tapSource) = (port, source)
        extraButtons = ExtraButtons()
        resetGesture()
    }

    private func stopTap() {
        guard let port = tap else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes)
        CFMachPortInvalidate(port)
        (tap, tapSource) = (nil, nil)
        glide.stop()
    }

    private func resetGesture() {
        recognizer = GestureRecognizer()
        withheldPress = nil
    }

    fileprivate func handle(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            resetGesture()  // events were missed meanwhile
            extraButtons = ExtraButtons()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        case .scrollWheel:
            if event.getIntegerValueField(.eventSourceUserData) == glideMarker { return pass }
            let lines = Pref.isOn(Pref.constantScroll) ? max(1, UserDefaults.standard.integer(forKey: Pref.linesPerNotch)) : nil
            adjustScroll(event, invert: Pref.isOn(Pref.reverseScroll), linesPerNotch: lines)
            guard Pref.isOn(Pref.smoothScroll), let notch = glideLines(event) else { return pass }
            glide.add(linesX: notch.x, linesY: notch.y)
            return nil
        case .otherMouseDown, .otherMouseUp, .otherMouseDragged:
            let button = Int(event.getIntegerValueField(.mouseEventButtonNumber))
            let action = Pref.action(forButton: button)
            let verdict = extraButtons.handle(type, button: button, hasAction: action != .normalClick)
            if type == .otherMouseDown { DispatchQueue.main.async { Pref.remember(button: button) } }
            if verdict.fire { actionQueue.async { action.run() } }
            return verdict.swallow ? nil : pass
        default:
            guard Pref.isOn(Pref.gestures) else {
                resetGesture()
                return pass
            }
        }

        if type == .rightMouseDown { withheldPress = event.copy() }
        let verdict = recognizer.handle(type,
                                        dx: event.getDoubleValueField(.mouseEventDeltaX),
                                        dy: event.getDoubleValueField(.mouseEventDeltaY))
        switch verdict {
        case .pass:
            return pass
        case .swallow:
            return nil
        case .click:
            withheldPress?.tapPostEvent(proxy)  // enters the stream after this tap, before the release
            withheldPress = nil
            return pass
        case .perform(let gesture):
            actionQueue.async { Pref.action(for: gesture).run() }
            return nil
        }
    }

    // MARK: Menus

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            menu.addItem(item("Open Accessibility Settings…", #selector(openAccessibility)))
            menu.addItem(.separator())
        }
        let power = item(Pref.isOn(Pref.enabled) ? "Turn MouseKit Off" : "Turn MouseKit On", #selector(toggle))
        power.representedObject = Pref.enabled
        menu.addItem(power)
        menu.addItem(.separator())
        for (title, key) in [("Reverse Mouse Wheel", Pref.reverseScroll), ("Smooth Scrolling", Pref.smoothScroll),
                             ("Constant Scroll Speed", Pref.constantScroll),
                             ("No Mouse Acceleration", Pref.linearPointer), ("Mouse Gestures", Pref.gestures)] {
            let toggle = item(title, #selector(toggle))
            toggle.representedObject = key
            toggle.state = Pref.isOn(key) ? .on : .off
            menu.addItem(toggle)
        }
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(showSettings), ","))
        menu.addItem(.separator())
        menu.addItem(item("Quit MouseKit", #selector(quit), "q"))
    }

    /// Never visible in a menu bar app; it only makes ⌘W and ⌘Q work in the Settings window.
    private func keyboardMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w"))
        menu.addItem(item("Quit MouseKit", #selector(quit), "q"))
        let root = NSMenu()
        let holder = NSMenuItem()
        holder.submenu = menu
        root.addItem(holder)
        return root
    }

    private func item(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func toggle(_ item: NSMenuItem) {
        guard let key = item.representedObject as? String else { return }
        UserDefaults.standard.set(!Pref.isOn(key), forKey: key)
    }

    @objc private func showSettings() {
        NSApp.activate()
        settingsWindow.makeKeyAndOrderFront(nil)
    }

    @objc private func openAccessibility() { openAccessibilitySettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}

let app = App()
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.delegate = app
NSApplication.shared.run()
