import AppKit

/// The window under the menu bar icon. It's borderless and clear, so the glass, its shadow
/// and the content are all drawn by SwiftUI and move together.
final class Panel: NSPanel {
    /// Room around the glass for its shadow.
    static let margin: CGFloat = 24

    /// Told when Escape asks the panel to close.
    var closes: () -> Void = {}

    override var canBecomeKey: Bool {
        true
    }

    convenience init() {
        self.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        level = .popUpMenu
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override func cancelOperation(_ sender: Any?) {
        closes()
    }

    /// Hangs the glass from the icon with a gap from the menu bar and the screen's right edge,
    /// in a window tall enough for `height` of content and its shadow. The clear part below
    /// shorter content lets clicks through.
    static func frame(below icon: NSRect, height: CGFloat, in visibleFrame: NSRect) -> NSRect {
        let x = min(icon.minX, visibleFrame.maxX - Design.menuWidth - Design.tileSpacing)
        return NSRect(x: x, y: icon.minY - Design.tileSpacing - height, width: Design.menuWidth, height: height)
            .insetBy(dx: -margin, dy: -margin)
    }

    /// Fades the panel and the windows that belong to it, inside an animation.
    func fade(to alpha: CGFloat) {
        for window in [self] + (childWindows ?? []) {
            window.animator().alphaValue = alpha
        }
    }
}
