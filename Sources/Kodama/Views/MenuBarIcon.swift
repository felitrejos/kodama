import AppKit

/// Kodama's menu bar glyph: the spirit from the app icon, as a symbol macOS tints like any
/// other menu bar icon. It falls asleep while what you hear is muted, and its rope can be red.
final class MenuBarIcon: NSImageView {
    static let ropeColor = NSColor(srgbRed: 1, green: 0.33, blue: 0.2, alpha: 1)
    private static let plain = NSImage.SymbolConfiguration(pointSize: 14.5, weight: .regular, scale: .large)

    func show(muted: Bool, redRope: Bool) {
        symbolConfiguration = redRope ? Self.plain.applying(.init(paletteColors: [.labelColor, Self.ropeColor])) : Self.plain
        image = NSImage(symbolName: muted ? "kodama.asleep" : "kodama", bundle: #bundle, variableValue: 1)
    }

    /// Centres it in the status item's button, which passes its tint on.
    func place(in button: NSStatusBarButton) {
        setAccessibilityElement(false)
        translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(self)
        NSLayoutConstraint.activate([
            centerXAnchor.constraint(equalTo: button.centerXAnchor),
            centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
    }

    /// Clicks are the button's.
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
