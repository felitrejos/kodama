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
    private var stage: OpeningStage?
    private var guide: Guide?
    private var visits: Visits?
    private lazy var updater = Updater(show: { [weak self] in self?.openUpdate(focused: $0) }, close: { [weak self] in self?.update?.close() })

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = mainMenu
        let menuBar = MenuBarController(model: model) { [weak self] in self?.openSettings() }
        menuBar.isTaken = { [weak self] in self?.guide != nil && NSApp.isActive }
        self.menuBar = menuBar
        letSpiritsOut(from: menuBar)
        model.soundMenu.failed = { SoundMenuPrompt.showFailure($0) }
        updater.start()
        SoundMenuPrompt.askIfNeeded(model.soundMenu) { [weak self] in
            guard let self, !model.store.settings.hasSeenOpening else {
                return
            }
            // The icon needs a moment to find its place in the menu bar.
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                self.playOpening()
            }
        }
    }

    private func letSpiritsOut(from menuBar: MenuBarController) {
        let visits = Visits(store: model.store, devices: model.devices, rooms: model.rooms, here: Set(model.devices.outputs.map(\.uid))) { [weak menuBar] in
            guard let screen = menuBar?.screen, let icon = menuBar?.iconFrame else {
                return nil
            }
            return Visits.Spot(screen: screen.frame, menuBarHeight: screen.frame.maxY - screen.visibleFrame.maxY, icon: icon)
        } landed: { [weak menuBar] in
            menuBar?.bounceIcon()
        }
        visits.isTaken = { [weak self, weak menuBar] in menuBar?.isOpen == true || self?.stage != nil || self?.guide != nil }
        menuBar.opens = { [weak visits] in visits?.leave() }
        model.outputsChanged = { [weak visits] in visits?.outputsChanged() }
        model.rooms.volumeTurned = { [weak visits] in visits?.volumeTurned() }
        self.visits = visits
    }

    // MARK: - The opening

    private func playOpening() {
        guard stage == nil, let menuBar, let screen = menuBar.screen, let icon = menuBar.iconFrame else {
            return
        }
        settings?.close()
        guide?.card.close()
        visits?.leave()
        let outputs = Opening.cast(from: model.devices)
        guard let first = outputs.first, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            model.store.settings.hasSeenOpening = true
            return openGuide()
        }
        let sound = SpeakerSound(model: model, outputs: outputs)
        let opening = Opening(outputs: outputs, sound: sound)
        let stage = OpeningStage(opening: opening, on: screen, icon: icon) { [devices = model.devices] in
            devices.isMuted(first) || (devices.volume(of: first) ?? 1) < 0.05
        }
        sound.isAsking = { [weak stage] in stage?.stepBack($0) }
        opening.ended = { [weak self] in self?.openingEnded() }
        self.stage = stage
        menuBar.setIconHidden(true)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        stage.begin()
    }

    private func openingEnded() {
        stage?.end()
        stage = nil
        model.store.settings.hasSeenOpening = true
        menuBar?.setIconHidden(false)
        // Going to another app ends the opening, and it shouldn't pull you back.
        if NSApp.isActive {
            openGuide()
        }
        leaveDock()
    }

    private func openGuide() {
        guard let icon = menuBar?.iconFrame, let screen = menuBar?.screen else {
            return
        }
        let guide = Guide { [weak self] in self?.openSettings() }
        self.guide = guide
        guide.open(below: icon, on: screen)
        present(guide.card)
    }

    /// Opening Kodama again, from Finder or Spotlight, shows its Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    /// Not during the opening, whose stage would cover it.
    @objc private func openSettings() {
        guard stage == nil else {
            return
        }
        let window = settings ?? GlassWindow(size: SettingsView.size, content: SettingsView(model: model, updates: updater) { [weak self] in self?.playOpening() })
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
        } else if window == guide?.card {
            guide?.close()
            guide = nil
        }
        leaveDock()
    }

    /// Unless a window is still open.
    private func leaveDock() {
        if settings == nil, update == nil, guide == nil, stage == nil {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
