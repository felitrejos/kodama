import SwiftUI

/// Lets spirits out onto your desktop, under the menu bar and over everything else but
/// full-screen apps. They take no clicks.
@MainActor
final class Visits {
    private let store: SettingsStore
    private let devices: Devices
    private let rooms: Rooms
    private let menuBar: MenuBarController
    private var returns: Returns
    private var waiting: [AudioDevice] = []
    private var chorus: Chorus?
    private var window: NSWindow?
    private var frames: FrameLoop?
    private var wakeObserver: NSObjectProtocol?
    /// Whether something else has the stage.
    var isTaken: () -> Bool = { false }

    /// How far from the icon a spirit hangs, and the room it needs to its sides.
    private static let reach: CGFloat = 84
    private static let room: CGFloat = 140
    /// What macOS shows of the volume takes this much of the screen's top right corner.
    private static let volumeDisplayWidth: CGFloat = 320

    init(store: SettingsStore, devices: Devices, rooms: Rooms, menuBar: MenuBarController) {
        self.store = store
        self.devices = devices
        self.rooms = rooms
        self.menuBar = menuBar
        returns = Returns(here: Set(devices.outputs.map(\.uid)))
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.returns.wake(at: .now)
            }
        }
    }

    /// Speakers connected or left.
    func outputsChanged() {
        let arrived = returns.follow(Set(devices.outputs.map(\.uid)), at: .now)
        waiting.removeAll { !devices.outputs.contains($0) }
        guard store.settings.letsSpiritsOut else {
            return
        }
        waiting += devices.visitors.filter { arrived.contains($0.uid) }
        greetNext()
    }

    /// You turned the sound up or down.
    func volumeTurned() {
        let levels = rooms.levels
        guard store.settings.letsSpiritsOut, !isTaken(), chorus?.take(levels) != true else {
            return
        }
        if chorus != nil {
            end()
        }
        guard window == nil, let screen = menuBar.screen, let icon = menuBar.iconFrame else {
            return
        }
        let width = ChorusView.width
        let right = min(icon.midX + width / 2, screen.frame.maxX - Self.volumeDisplayWidth)
        let shown = levels.prefix(Int((right - screen.frame.minX) / width))
        guard !shown.isEmpty else {
            return
        }
        let chorus = Chorus(
            Array(shown), menuBarHeight: screen.frame.maxY - screen.visibleFrame.maxY,
            isStill: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        let frame = NSRect(
            x: right - width * CGFloat(shown.count), y: screen.frame.maxY - ChorusView.height, width: width * CGFloat(shown.count), height: ChorusView.height)
        let looks = Dictionary(uniqueKeysWithValues: shown.map { ($0.speaker.uid, store.settings.look(of: $0.speaker.uid)) })
        show(ChorusView(chorus: chorus, looks: looks), in: frame) { [weak self] elapsed in
            chorus.advance(by: elapsed)
            if chorus.isOver {
                self?.end()
                self?.greetNext()
            }
        }
        self.chorus = chorus
    }

    /// Clears the desktop at once.
    func leave() {
        waiting = []
        end()
    }

    private func greetNext() {
        guard window == nil, !waiting.isEmpty else {
            return
        }
        let output = waiting.removeFirst()
        guard !isTaken(), let screen = menuBar.screen, let icon = menuBar.iconFrame else {
            return greetNext()
        }
        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        let peek = Peek(
            id: output.uid, name: store.settings.name(of: output), shape: output.spirit, menuBarHeight: menuBarHeight,
            isStill: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        // Towards the middle of the screen, where there's room.
        let x = icon.midX - screen.frame.midX > 0 ? icon.midX - Self.reach : icon.midX + Self.reach
        let left = min(x, icon.midX) - Self.room
        let frame = NSRect(x: left, y: 0, width: abs(icon.midX - x) + 2 * Self.room, height: peek.ceiling * peek.unit + 60)
            .offsetBy(dx: 0, dy: screen.frame.maxY - peek.ceiling * peek.unit - 60)
        let spot = CGRect(x: icon.midX - 9 - frame.minX, y: screen.frame.maxY - icon.midY - 9, width: 18, height: 18)
        show(PeekView(peek: peek, look: store.settings.look(of: output.uid), x: x - frame.minX, icon: spot), in: frame) { [weak self] elapsed in
            peek.advance(by: elapsed)
            guard peek.step == .over else {
                return
            }
            self?.end()
            if peek.flight != nil {
                self?.menuBar.bounceIcon()
            }
            self?.greetNext()
        }
    }

    private func show(_ content: some View, in frame: NSRect, advance: @escaping (Double) -> Void) {
        let window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.level = OpeningStage.level
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .ignoresCycle]
        let host = NSHostingView(rootView: content)
        host.safeAreaRegions = []
        host.sizingOptions = []
        window.contentView = host
        window.orderFrontRegardless()
        self.window = window
        frames = FrameLoop(in: window, advance: advance)
    }

    private func end() {
        chorus = nil
        frames?.stop()
        frames = nil
        window?.contentView = nil
        window?.close()
        window = nil
    }
}
