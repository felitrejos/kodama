import AppKit
import Testing

@MainActor
struct PanelPlacementTests {
    private let screen = NSRect(x: 0, y: 0, width: 1512, height: 949)

    private func glass(iconAt x: CGFloat) -> NSRect {
        let icon = NSRect(x: x, y: 949, width: 32, height: 33)
        return Panel.frame(below: icon, height: 500, in: screen).insetBy(dx: Panel.margin, dy: Panel.margin)
    }

    @Test func theGlassHangsFromTheIconWithAGapBelowTheMenuBar() {
        #expect(glass(iconAt: 600) == NSRect(x: 600, y: 949 - 8 - 500, width: Design.menuWidth, height: 500))
    }

    @Test func theGlassKeepsAGapFromTheRightEdge() {
        #expect(glass(iconAt: 1450).maxX == screen.maxX - 8)
    }
}
