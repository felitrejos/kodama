import SwiftUI

/// The peek under the menu bar. The top of the view is the top of the screen.
struct PeekView: View {
    let peek: Peek
    let look: Look
    /// Where the spirit hangs, across the view.
    let x: CGFloat
    /// The menu bar icon it leaves for.
    let icon: CGRect

    static let tagHeight: CGFloat = 26

    var body: some View {
        let floor = (peek.ceiling + peek.dip.value) * peek.unit
        ZStack(alignment: .topLeading) {
            Color.clear
            NamePlate(name: peek.spirit.name)
                .scaleEffect(peek.isStill ? 1 : 0.86 + 0.14 * peek.tag.value)
                .opacity(peek.tag.value)
                .position(x: x, y: floor + Self.tagHeight / 2)
            spirit(standingAt: floor)
                .opacity(peek.opacity)
        }
        .environment(\.colorScheme, .dark)
        .accessibilityHidden(true)
    }

    private func spirit(standingAt floor: CGFloat) -> some View {
        let shape = peek.spirit.shape
        let unit = peek.unit
        let way = flight(from: CGPoint(x: x, y: floor))
        return StagedSpirit(actor: peek.spirit, look: look, pose: peek.spirit.pose, unit: unit, hasShadow: false)
            .scaleEffect(way.scale, anchor: .bottom)
            .position(x: way.foot.x, y: way.foot.y - shape.ground * shape.side * unit / 2)
    }

    /// Thrown just hard enough to stop rising at the icon.
    private func flight(from foot: CGPoint) -> (foot: CGPoint, scale: CGFloat) {
        guard let time = peek.flight else {
            return (foot, 1)
        }
        let climbed = 1 - (1 - time) * (1 - time)
        let end = icon.height / (peek.spirit.shape.height * peek.unit)
        return (CGPoint(x: foot.x + (icon.midX - foot.x) * time, y: foot.y + (icon.maxY - foot.y) * climbed), pow(end, time))
    }
}

/// The glass a speaker's name is on, under its spirit.
struct NamePlate: View {
    let name: String

    var body: some View {
        Text(name)
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: 220)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 12)
            .frame(height: PeekView.tagHeight)
            .glassEffect(.regular, in: .capsule)
    }
}
