import SwiftUI

/// Lets spirits out onto your desktop, under the menu bar and over everything else but
/// full-screen apps. They take no clicks.
@MainActor
final class Visits {
    private let store: SettingsStore
    private let devices: Devices
    private let rooms: Rooms
    private let spot: () -> Spot?
    private let landed: () -> Void
    private var returns: Returns
    private var waiting: [AudioDevice] = []
    private(set) var peek: Peek?
    private(set) var chorus: Chorus?
    private(set) var window: NSWindow?
    private var frames: FrameLoop?
    /// Whether something else has the stage.
    var isTaken: () -> Bool = { false }

    /// Where the menu bar icon is.
    struct Spot {
        let screen: NSRect
        let menuBarHeight: CGFloat
        let icon: NSRect
    }

    /// How far from the icon a spirit hangs, and the room it needs to its sides.
    private static let reach: CGFloat = 84
    private static let room: CGFloat = 140
    /// What macOS shows of the volume takes this much of the screen's top right corner.
    private static let volumeDisplayWidth: CGFloat = 320

    /// - Parameters:
    ///   - here: The UIDs of the speakers that are no news.
    ///   - landed: Told when a spirit has reached the icon.
    init(store: SettingsStore, devices: Devices, rooms: Rooms, here: Set<String>, spot: @escaping () -> Spot?, landed: @escaping () -> Void) {
        self.store = store
        self.devices = devices
        self.rooms = rooms
        self.spot = spot
        self.landed = landed
        returns = Returns(here: here)
        for wake in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            _ = NSWorkspace.shared.notificationCenter.addObserver(forName: wake, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.returns.wake(at: .now)
                }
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
        guard store.settings.letsSpiritsOut, !isTaken(), let spot = spot() else {
            return
        }
        let width = ChorusView.width
        let right = min(spot.icon.midX + width / 2, spot.screen.maxX - Self.volumeDisplayWidth)
        let levels = Array(rooms.levels.prefix(max(Int((right - spot.screen.minX) / width), 0)))
        guard !levels.isEmpty, chorus?.take(levels) != true else {
            return
        }
        if chorus != nil {
            end()
        }
        guard window == nil else {
            return
        }
        let chorus = Chorus(levels, menuBarHeight: spot.menuBarHeight, isStill: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        let across = width * CGFloat(levels.count)
        let frame = NSRect(x: right - across, y: spot.screen.maxY - ChorusView.height, width: across, height: ChorusView.height)
            .insetBy(dx: -ChorusView.brim, dy: 0)
        let looks = Dictionary(uniqueKeysWithValues: levels.map { ($0.speaker.uid, store.settings.look(of: $0.speaker.uid)) })
        self.chorus = chorus
        show(ChorusView(chorus: chorus, looks: looks), in: frame)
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
        guard !isTaken(), let spot = spot() else {
            return greetNext()
        }
        let (screen, icon) = (spot.screen, spot.icon)
        let peek = Peek(
            id: output.uid, name: store.settings.name(of: output), shape: output.spirit, menuBarHeight: spot.menuBarHeight,
            isStill: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        // Towards the middle of the screen, where there's room.
        let x = icon.midX > screen.midX ? icon.midX - Self.reach : icon.midX + Self.reach
        let left = min(x, icon.midX) - Self.room
        let frame = NSRect(x: left, y: 0, width: abs(icon.midX - x) + 2 * Self.room, height: peek.ceiling * peek.unit + 60)
            .offsetBy(dx: 0, dy: screen.maxY - peek.ceiling * peek.unit - 60)
        let target = CGRect(x: icon.midX - 9 - frame.minX, y: screen.maxY - icon.midY - 9, width: 18, height: 18)
        self.peek = peek
        show(PeekView(peek: peek, look: store.settings.look(of: output.uid), x: x - frame.minX, icon: target), in: frame)
    }

    /// - Parameter elapsed: Seconds since the last frame.
    func advance(by elapsed: Double) {
        peek?.advance(by: elapsed)
        chorus?.advance(by: elapsed)
        guard peek?.step == .over || chorus?.isOver == true else {
            return
        }
        if peek?.flight != nil {
            landed()
        }
        end()
        greetNext()
    }

    private func show(_ content: some View, in frame: NSRect) {
        let window = VisitPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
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
        frames = FrameLoop(in: window) { [weak self] in self?.advance(by: $0) }
    }

    private func end() {
        peek = nil
        chorus = nil
        frames?.stop()
        frames = nil
        window?.contentView = nil
        window?.close()
        window = nil
    }

    private final class VisitPanel: NSPanel {
        /// Reaches up behind the menu bar, which AppKit would keep a window out of.
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
            frameRect
        }
    }
}
