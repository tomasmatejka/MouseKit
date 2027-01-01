import ServiceManagement
import SwiftUI

/// Stored settings. The window writes them with @AppStorage, the app reads them on every event.
enum Pref {
    static let enabled = "enabled"  // the main switch
    static let reverseScroll = "invertScroll"
    static let constantScroll = "constantScroll"
    static let linesPerNotch = "linesPerNotch"
    static let smoothScroll = "smoothScroll"
    static let linearPointer = "linearPointer"
    static let gestures = "gestures"

    static let seenButtons = "seenButtons"  // numbers above the common ones, such as "5 6"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            enabled: true, reverseScroll: true, constantScroll: true, linesPerNotch: 3, smoothScroll: true, linearPointer: true, gestures: true,
        ])
    }

    static func isOn(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: key) }
    static func buttonKey(_ button: Int) -> String { "button.\(button)" }
    static func action(forButton button: Int) -> Action {
        UserDefaults.standard.string(forKey: buttonKey(button)).flatMap(Action.init) ?? ExtraButton.defaultAction(button)
    }
    static func buttons(in seen: String?) -> [Int] { (seen ?? "").split(separator: " ").compactMap { Int($0) } }
    /// Remembers a button beyond the common ones, so that Settings can offer it.
    static func remember(button: Int) {
        let seen = buttons(in: UserDefaults.standard.string(forKey: seenButtons))
        guard !ExtraButton.common.contains(button), !seen.contains(button) else { return }
        UserDefaults.standard.set((seen + [button]).sorted().map(String.init).joined(separator: " "), forKey: seenButtons)
    }

    static func actionKey(_ gesture: Gesture) -> String { "action.\(gesture.rawValue)" }
    static func action(for gesture: Gesture) -> Action {
        UserDefaults.standard.string(forKey: actionKey(gesture)).flatMap(Action.init) ?? gesture.defaultAction
    }
}

func openAccessibilitySettings() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
}

private let paneWidth: CGFloat = 480

// MARK: - General

struct GeneralPane: View {
    @AppStorage(Pref.enabled) private var enabled = true
    @AppStorage(Pref.reverseScroll) private var reverseScroll = true
    @AppStorage(Pref.constantScroll) private var constantScroll = true
    @AppStorage(Pref.linesPerNotch) private var lines = 3
    @AppStorage(Pref.smoothScroll) private var smoothScroll = true
    @AppStorage(Pref.linearPointer) private var linearPointer = true
    @State private var trusted = AXIsProcessTrusted()
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("MouseKit").font(.title2.weight(.semibold))
                        Text(trusted ? (enabled ? "On" : "Off. The mouse works the way macOS sets it.") : "Allow MouseKit in Accessibility so it can change scrolling and gestures.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if !trusted {
                            Button("Open Accessibility Settings…", action: openAccessibilitySettings).padding(.top, 5)
                        }
                    }
                    Spacer()
                    Toggle("MouseKit", isOn: $enabled).labelsHidden().toggleStyle(.switch).controlSize(.large)
                }
            }
            Section("Scrolling") {
                Toggle(isOn: $reverseScroll) {
                    Text("Reverse the mouse wheel")
                    Text("The trackpad keeps its own direction.")
                }
                Toggle(isOn: $smoothScroll) {
                    Text("Smooth scrolling")
                    Text("The page glides instead of jumping with every notch.")
                }
                Toggle(isOn: $constantScroll) {
                    Text("Scroll at a constant speed")
                    Text("Turning the wheel faster doesn’t scroll further per notch.")
                }
                LabeledContent("Lines per notch") {
                    HStack(spacing: 6) {
                        Text("\(lines)").monospacedDigit()
                        Stepper("Lines per notch", value: $lines, in: 1...10).labelsHidden()
                    }
                }
                .disabled(!constantScroll)
            }
            Section("Pointer") {
                Toggle(isOn: $linearPointer) {
                    Text("Turn off mouse acceleration")
                    Text("The pointer moves as far as your hand does, at any speed.")
                }
            }
            Section {
                Toggle(isOn: Binding(get: { opensAtLogin }, set: setOpensAtLogin)) {
                    Text("Open at login")
                    if let loginError { Text(loginError).foregroundStyle(.red) }
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: paneWidth)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(tick) { _ in
            trusted = AXIsProcessTrusted()
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func setOpensAtLogin(_ on: Bool) {
        loginError = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if on, SMAppService.mainApp.status == .requiresApproval {
                loginError = "Allow MouseKit in System Settings › General › Login Items."
            }
        } catch {
            loginError = error.localizedDescription
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}

// MARK: - Gestures

struct GesturesPane: View {
    @AppStorage(Pref.gestures) private var enabled = true

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $enabled) {
                    Text("Use mouse gestures")
                    Text("A plain right click still works. It opens the menu when you release the button.")
                }
            }
            Section {
                ForEach(Gesture.allCases, id: \.self) { GestureRow(gesture: $0) }
            }
            .disabled(!enabled)
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: paneWidth)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct GestureRow: View {
    let gesture: Gesture
    @AppStorage private var action: Action

    init(gesture: Gesture) {
        self.gesture = gesture
        _action = AppStorage(wrappedValue: gesture.defaultAction, Pref.actionKey(gesture))
    }

    var body: some View {
        ActionRow(title: gesture.title, hint: gesture.hint, actions: Action.allCases.filter { $0 != .normalClick }, action: $action) {
            GesturePicture(gesture: gesture)
        }
    }
}

private struct ActionRow<Picture: View>: View {
    let title: String
    let hint: String
    let actions: [Action]
    @Binding var action: Action
    @ViewBuilder let picture: Picture

    var body: some View {
        HStack(spacing: 12) {
            picture
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(hint).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Picker(title, selection: $action) {
                ForEach(actions, id: \.self) { Text($0.title) }
            }
            .labelsHidden()
            .fixedSize()
        }
    }
}

// MARK: - Buttons

struct ButtonsPane: View {
    @AppStorage(Pref.seenButtons) private var seen = ""

    var body: some View {
        Form {
            Section {
                ForEach(ExtraButton.common + Pref.buttons(in: seen), id: \.self) { ButtonRow(button: $0) }
            } footer: {
                Text("Does your mouse have more buttons? Press one and it appears here.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: paneWidth)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ButtonRow: View {
    let button: Int
    @AppStorage private var action: Action

    init(button: Int) {
        self.button = button
        _action = AppStorage(wrappedValue: ExtraButton.defaultAction(button), Pref.buttonKey(button))
    }

    var body: some View {
        ActionRow(title: ExtraButton.title(button), hint: ExtraButton.hint(button), actions: Action.allCases, action: $action) {
            ButtonPicture(button: button)
        }
    }
}

// MARK: - Window

func makeSettingsWindow() -> NSWindow {
    let tabs = NSTabViewController()
    tabs.tabStyle = .toolbar
    func add(_ view: some View, _ title: String, _ symbol: String) {
        let host = NSHostingController(rootView: view)
        host.sizingOptions = .preferredContentSize
        host.title = title
        let item = NSTabViewItem(viewController: host)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        tabs.addTabViewItem(item)
    }
    add(GeneralPane(), "General", "gearshape")
    add(GesturesPane(), "Gestures", "hand.draw")
    add(ButtonsPane(), "Buttons", "computermouse")

    let window = NSWindow(contentViewController: tabs)
    window.styleMask = [.titled, .closable]
    window.toolbarStyle = .preference
    window.isReleasedWhenClosed = false
    window.center()
    return window
}
