import SwiftUI

/// A page and the one you opened from it, which slides in over it and back out. Whichever
/// lands runs a little past its place, and the tile they share takes the knock.
struct Pages<Parent: View, Child: View, Tile: View>: View, Animatable {
    /// 0 with the child showing, 1 back at the parent, and beyond either as it lands.
    var swiped: Double
    let width: CGFloat
    let reduced: Bool
    @ViewBuilder let parent: Parent
    @ViewBuilder let child: Child
    @ViewBuilder let tile: Tile

    /// Where the child leaves, short of 1 so that settling there doesn't bring it back.
    private static var gone: Double { 0.999 }

    nonisolated var animatableData: Double {
        get { swiped }
        set { swiped = newValue }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            parent
                .modifier(Slide(swiped: swiped, width: width, isChild: false, reduced: reduced))
                .disabled(swiped <= 0)
            if swiped < Self.gone {
                child
                    .modifier(Slide(swiped: swiped, width: width, isChild: true, reduced: reduced))
                    .transition(.identity)
            }
            tile
                .modifier(Knock(push: (swiped - min(max(swiped, 0), 1)) * width))
        }
    }
}

private extension EnvironmentValues {
    /// How far the page is from its place, for what moves less than it does. 0 once it runs past.
    @Entry var slide: CGFloat = 0
}

private struct Slide: ViewModifier {
    /// How much of the way the parent moves along.
    static let parallax = 0.73

    let swiped: Double
    let width: CGFloat
    let isChild: Bool
    let reduced: Bool

    func body(content: Content) -> some View {
        let offset = reduced ? 0 : width * (isChild ? swiped : (swiped - 1) * Self.parallax)
        content
            .environment(\.slide, isChild ? max(offset, 0) : min(offset, 0))
            .offset(x: offset)
            .opacity(reduced ? (isChild ? 1 - swiped : swiped) : isChild ? 1 : min(1, swiped * 1.15))
            .mask(alignment: .leading) { Veil(swiped: reduced || isChild ? 1 : swiped, width: width) }
    }
}

/// Keeps a part of a page's header from moving as far as the page does.
struct Pinned: ViewModifier {
    /// How much of the page's way it stays behind, 1 to not move at all.
    let held: Double
    @Environment(\.slide) private var slide

    func body(content: Content) -> some View {
        content.offset(x: -slide * held)
    }
}

/// Shoves a tile along with a page that ran `push` points past its place, and squashes it.
private struct Knock: ViewModifier {
    let push: CGFloat

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: 1 - abs(push) * 0.016, y: 1 + abs(push) * 0.006, anchor: push < 0 ? .leading : .trailing)
            .offset(x: push * 0.5)
    }
}

/// The arrow from a section to the page you opened from it, there once the page is close.
struct Crumb: View {
    @Environment(\.slide) private var slide

    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.tertiary)
            .opacity(1 - slide / 120)
            .modifier(Pinned(held: 0.58))
            .accessibilityHidden(true)
    }
}

/// Uncovers the parent as far as the child has moved off it, with a soft edge.
private struct Veil: View {
    let swiped: Double
    let width: CGFloat

    var body: some View {
        let edge = max(0, swiped * width - 8 * (1 - swiped))
        let clearing = min(max((swiped - 0.62) / 0.3, 0), 1)
        let fade = min(80, edge) * (1 - clearing * clearing * (3 - 2 * clearing))
        HStack(spacing: 0) {
            Color.black
                .frame(width: edge - fade)
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: fade)
            Spacer(minLength: 0)
        }
        .frame(width: width)
    }
}
