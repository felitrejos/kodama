import AppKit

/// The menu a right-click on the icon shows.
@MainActor
final class IconMenu: NSObject {
    let menu = NSMenu()

    private let openSettings: () -> Void

    init(openSettings: @escaping () -> Void) {
        self.openSettings = openSettings
        super.init()
        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.items = [settings, .separator(), .quitKodama]
    }

    @objc private func showSettings() {
        openSettings()
    }
}

extension NSMenuItem {
    static var quitKodama: NSMenuItem {
        NSMenuItem(title: "Quit Kodama", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }
}
