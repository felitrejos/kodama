import SwiftUI

/// Shared measurements and timings, so every part of the menu feels like one piece. The grid
/// is Magi's: rows sit 16 pt in from the glass, half from the list and half from the row.
enum Design {
    static let menuWidth: CGFloat = 340
    static let panelCornerRadius: CGFloat = 22
    static let tileCornerRadius: CGFloat = 18
    static let tileSpacing: CGFloat = 8
    static let tileHeight: CGFloat = 44
    static let clearingInset: CGFloat = 6
    static let clearingCornerRadius: CGFloat = 16
    static let maxPanelHeight: CGFloat = 620
    static let maxPanelScreenShare: CGFloat = 0.7
    static let rowHeight: CGFloat = 34
    static let listInset: CGFloat = 8
    static let rowInset: CGFloat = 8
    static let rowVerticalPadding: CGFloat = 4
    static let symbolSize: CGFloat = 26
    static let symbolFontSize: CGFloat = 13
    static let sliderWidth: CGFloat = 100
    static let sliderHeight: CGFloat = 20
    /// How far one arrow key or VoiceOver swipe moves a volume.
    static let volumeStep = 0.05
    static let animation = Animation.snappy(duration: 0.25)

    /// Under Reduce Motion rows appear and go in place instead of sliding.
    static func animation(reducingMotion: Bool) -> Animation? {
        reducingMotion ? nil : animation
    }
}

extension Color {
    /// The red of the spirits' rope.
    static let rope = Color(red: 0.9, green: 0.27, blue: 0.14)
}
