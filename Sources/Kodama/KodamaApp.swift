import AppKit

@main
enum Entry {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--list-devices") {
            listDevices()
            return
        }
        if CommandLine.arguments.contains("--list-apps") {
            for app in AudioAppCatalog.scan().apps {
                print("\(app.isPlaying ? "▶︎" : " ") \(app.name) — \(app.id), processes \(app.processes)")
            }
            return
        }
        // A second copy would capture the first one's output and feed it back, so leave.
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        guard !others.contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) else {
            return
        }
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        withExtendedLifetime(delegate) {
            NSApplication.shared.run()
        }
    }

    /// A quick look at what Kodama sees, without touching any audio.
    private static func listDevices() {
        for device in AudioDevice.all() {
            let roles = [device.isOutput ? "output" : nil, device.isInput ? "input" : nil].compactMap(\.self)
            let volume = device.hardwareVolume.map { " volume \(Int($0 * 100))%" } ?? ""
            print("\(device.name) [\(device.transport)] \(roles.joined(separator: "+")) @ \(Int(device.nominalSampleRate)) Hz\(volume) — \(device.uid)")
        }
        if let microphone = AudioDevice.calibrationMicrophone() {
            print("Calibration microphone: \(microphone.name)")
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = KodamaModel()
    private var menuBar: MenuBarController?
    private var settings: GlassWindow?
    private var update: GlassWindow?
    private lazy var updater = Updater(show: { [weak self] in self?.openUpdate(focused: $0) }, close: { [weak self] in self?.update?.close() })

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = mainMenu
        menuBar = MenuBarController(model: model) { [weak self] in self?.openSettings() }
        model.soundMenu.failed = { SoundMenuPrompt.showFailure($0) }
        SoundMenuPrompt.askIfNeeded(model.soundMenu)
        updater.start()
    }

    /// Opening Kodama again, from Finder or Spotlight, shows its Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    @objc private func openSettings() {
        let window = settings ?? GlassWindow(size: SettingsView.size, content: SettingsView(model: model, updates: updater) {})
        window.setFrameAutosaveName("settings")
        settings = window
        present(window)
    }

    /// An update Kodama found by itself shows up without taking the keyboard from you.
    private func openUpdate(focused: Bool) {
        let size = updater.status.step.size
        let window = update ?? GlassWindow(size: size, controls: [], content: UpdateView(status: updater.status).environment(\.appearsActive, true))
        window.resize(to: size)
        update = window
        if focused {
            present(window)
        } else if !window.isVisible {
            window.delegate = self
            window.orderFrontRegardless()
        }
    }

    /// Kodama is in the Dock and the app switcher only while it has a window.
    private func present(_ window: NSWindow) {
        window.delegate = self
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private var mainMenu: NSMenu {
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        let app = NSMenu()
        app.items = [settings, .separator(), .quitKodama]
        let window = NSMenu(title: "Window")
        window.items = [
            NSMenuItem(title: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w"),
            NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize), keyEquivalent: "m"),
        ]
        let menu = NSMenu()
        menu.items = [app, window].map { submenu in
            let item = NSMenuItem()
            item.submenu = submenu
            return item
        }
        return menu
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        let window = notification.object as? NSWindow
        if window == settings {
            settings = nil
        } else if window == update {
            update = nil
        }
        if settings == nil, update == nil {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
