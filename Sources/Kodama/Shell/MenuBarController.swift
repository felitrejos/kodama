import AppKit
import SwiftUI

/// Kodama's icon in the menu bar: a click opens the panel, a right-click or Control-click its
/// menu. The panel's SwiftUI view exists only while it shows, so a closed menu costs nothing.
@MainActor
final class MenuBarController: NSObject {
    private let model: KodamaModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let icon = MenuBarIcon()
    private let panel = Panel()
    private let iconMenu: IconMenu
    private var host: NSView?
    /// Whether something else hangs from the icon, so the panel stays closed.
    var isTaken: () -> Bool = { false }
    /// Told when the panel opens.
    var opens: () -> Void = {}

    var isOpen: Bool {
        host != nil
    }

    /// Close the panel on a click anywhere else, as a menu would: in another app, or in
    /// another of Kodama's windows.
    private var monitors: [Any] = []
    /// Close the panel when you switch to another app or Space.
    private var leaveObservers: [NSObjectProtocol] = []

    init(model: KodamaModel, openSettings: @escaping () -> Void) {
        self.model = model
        iconMenu = IconMenu(openSettings: openSettings)
        super.init()
        let button = item.button!
        button.setAccessibilityLabel("Kodama")
        button.setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Show Menu") { [weak self] in
            self?.showMenu(nil)
            return true
        }])
        button.target = self
        button.action = #selector(clicked)
        if #available(macOS 27, *) {
            item.expandedInterfaceDelegate = self
            button.sendAction(on: .rightMouseUp)
        } else {
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        panel.closes = { [weak self] in self?.close() }
        icon.place(in: button)
        Task { [icon] in
            var shown: IconLook?
            for await look in Observations({ IconLook(isMuted: model.rooms.isSoundMuted, hasRedRope: model.store.settings.showsRope) }) where look != shown {
                icon.show(muted: look.isMuted, redRope: look.hasRedRope)
                shown = look
            }
        }
    }

    private struct IconLook: Equatable {
        let isMuted: Bool
        let hasRedRope: Bool
    }

    @objc private func clicked() {
        guard let event = NSApp.currentEvent, event.window == item.button?.window,
            event.type == .rightMouseUp || event.modifierFlags.contains(.control)
        else {
            return host == nil ? open() : close()
        }
        showMenu(event)
    }

    /// Pops the menu for a click, or, from VoiceOver, hangs it from the icon as a menu bar
    /// menu would.
    private func showMenu(_ event: NSEvent?) {
        close()
        guard let event else {
            item.menu = iconMenu.menu
            item.button?.performClick(nil)
            item.menu = nil
            return
        }
        NSMenu.popUpContextMenu(iconMenu.menu, with: event, for: item.button!)
    }

    /// Where the icon is on the screen, for a spirit to land on.
    var iconFrame: NSRect? {
        item.button?.window?.frame
    }

    var screen: NSScreen? {
        item.button?.window?.screen ?? .main
    }

    func setIconHidden(_ hidden: Bool) {
        icon.alphaValue = hidden ? 0 : 1
        if !hidden {
            bounceIcon()
        }
    }

    func bounceIcon() {
        icon.addSymbolEffect(.bounce)
    }

    private func open() {
        guard !isTaken(), let icon = item.button?.window, let screen = icon.screen else {
            if #available(macOS 27, *) {
                item.expandedInterfaceSession?.cancel()
            }
            return
        }
        opens()
        model.setMenuOpen(true)
        let height = min(Design.maxPanelHeight, screen.visibleFrame.height * Design.maxPanelScreenShare)
        let host = NSHostingView(rootView: PanelView(height: height) { MenuContent(model: model) })
        host.sizingOptions = []
        panel.setFrame(Panel.frame(below: icon.frame, height: height, in: screen.visibleFrame), display: true)
        panel.alphaValue = 0
        panel.contentView = host
        self.host = host
        panel.layoutIfNeeded()
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.animate(.easeOut(duration: 0.18)) {
            panel.fade(to: 1)
        }
        if #unavailable(macOS 27) {
            // The click that opened it clears the highlight as it ends.
            Task {
                item.button?.highlight(self.host != nil)
            }
        }
        watchForLeaving()
    }

    private func watchForLeaving() {
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                guard let self, !iconTakesClick else {
                    return
                }
                close()
            },
            NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                if let self, let window = event.window, !belongsToPanel(window) {
                    close()
                }
                return event
            },
        ].compactMap(\.self)
        let workspace = NSWorkspace.shared.notificationCenter
        leaveObservers = [
            workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated {
                    if app?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                        self?.close()
                    }
                }
            },
            workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.close()
                }
            },
        ]
    }

    /// The panel, its popovers and the icon, whose own click toggles the panel.
    private func belongsToPanel(_ window: NSWindow) -> Bool {
        window == panel || window.parent == panel || window == item.button?.window
    }

    /// A click on the icon toggles the panel itself, so the click monitor leaves it alone.
    private var iconTakesClick: Bool {
        guard item.button?.window?.frame.contains(NSEvent.mouseLocation) == true else {
            return false
        }
        if #available(macOS 27, *) {
            return item.expandedInterfaceSession == nil
        }
        return true
    }

    private func close() {
        guard host != nil else {
            return
        }
        if #available(macOS 27, *), let session = item.expandedInterfaceSession {
            session.cancel()
        } else {
            hide(animated: true)
        }
    }

    private func hide(animated: Bool) {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        leaveObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        leaveObservers = []
        host = nil
        model.setMenuOpen(false)
        if #unavailable(macOS 27) {
            item.button?.highlight(false)
        }
        guard animated else {
            return remove()
        }
        NSAnimationContext.animate(.easeIn(duration: 0.12)) {
            panel.fade(to: 0)
        } completion: { [weak self] in
            if self?.host == nil {
                self?.remove()
            }
        }
    }

    private func remove() {
        panel.orderOut(nil)
        panel.contentView = nil
    }
}

@available(macOS 27, *)
extension MenuBarController: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
        host == nil ? open() : session.cancel()
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        hide(animated: animated)
    }
}
