import SwiftUI

/// Where the keyboard scrolls to for a row, so it stops clear of the fade below it.
struct Reveal: Hashable {
    static let fade: CGFloat = 36

    let id: String
}

/// Fades a list out at its bottom edge while there's more to scroll to.
private struct BottomFade: ViewModifier {
    @State private var hasMore = false
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) {
                $0.visibleRect.maxY < $0.contentSize.height - Design.listInset - 1
            } action: {
                hasMore = $1
            }
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(hasMore && contrast != .increased ? 0 : 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: Reveal.fade)
                }
                .animation(.easeOut(duration: 0.15), value: hasMore)
            }
    }
}

extension View {
    func fadesWhenMoreIsBelow() -> some View {
        modifier(BottomFade())
    }

    func reveals(_ id: String) -> some View {
        background {
            Color.clear
                .id(Reveal(id: id))
                .padding(.bottom, -Reveal.fade)
        }
    }
}
