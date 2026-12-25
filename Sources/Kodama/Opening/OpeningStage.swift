import SwiftUI

/// Puts the opening on screen and takes it away: a window under the menu bar, over all else.
@MainActor
final class OpeningStage {
    /// Just under the menu bar.
    private static let level = NSWindow.Level(Int(CGWindowLevelForKey(.mainMenuWindow)) - 1)

    private let window: StageWindow
    private let opening: Opening
    private let menuBarHeight: CGFloat
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval?
    private var observers: [NSObjectProtocol] = []

    /// - Parameter icon: Kodama's place in the menu bar, on the screen.
    init(opening: Opening, on screen: NSScreen, icon: NSRect, isSilent: @escaping () -> Bool) {
        self.opening = opening
        menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        let spot = CGRect(x: icon.midX - 9 - screen.frame.minX, y: screen.frame.maxY - icon.midY - 9, width: 18, height: 18)
        window = StageWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // Your desktop shows until the forest arrives, and takes no clicks meanwhile.
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.level = Self.level
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        window.acceptsMouseMovedEvents = true
        let host = NSHostingView(rootView: OpeningView(opening: opening, icon: spot, isSilent: isSilent))
        host.safeAreaRegions = []
        host.sizingOptions = []
        window.contentView = host
    }

    func begin() {
        window.makeKeyAndOrderFront(nil)
        let layout = StageLayout(size: window.frame.size, reach: opening.reach)
        opening.begin(ceiling: layout.ceiling, brim: menuBarHeight / layout.unit)
        let link = window.displayLink(target: self, selector: #selector(frame))
        link.add(to: .main, forMode: .common)
        self.link = link
        let stop: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.opening.stop() }
        }
        let stopIfLeft: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.window.level == Self.level else {
                    return
                }
                self.opening.stop()
            }
        }
        let stopIfMoved: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.window.screen?.frame != self.window.frame else {
                    return
                }
                self.opening.stop()
            }
        }
        // The stage is laid out for this screen, though the Dock coming and going changes
        // nothing, and nobody watches a screen that sleeps. Switching to another app ends it,
        // unless macOS's own question is what took over.
        observers = [
            NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main, using: stopIfLeft),
            NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: stopIfMoved),
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main, using: stop),
        ]
    }

    /// Lets macOS's own windows, such as the microphone question, come out on top.
    func stepBack(_ stepsBack: Bool) {
        window.level = stepsBack ? .normal : Self.level
    }

    func end() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
        window.ignoresMouseEvents = true
        NSAnimationContext.animate(.easeInOut(duration: 0.6)) {
            window.animator().alphaValue = 0
        } completion: { [self] in
            link?.invalidate()
            link = nil
            window.contentView = nil
            window.close()
        }
    }

    @objc private func frame(_ link: CADisplayLink) {
        opening.advance(by: link.targetTimestamp - (lastFrame ?? link.timestamp))
        lastFrame = link.targetTimestamp
    }

    private final class StageWindow: NSWindow {
        override var canBecomeKey: Bool { true }

        /// Covers the menu bar's strip too, which AppKit would keep a window out of.
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
            frameRect
        }
    }
}
