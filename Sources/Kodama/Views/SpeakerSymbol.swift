import SwiftUI

/// A speaker's glyph, in a circle filled with the accent colour while it's ticked, as in
/// Control Center's Sound module.
struct SpeakerSymbol: View {
    let symbol: String
    let isActive: Bool

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: Design.symbolFontSize, weight: .semibold))
            .foregroundStyle(isActive ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(0.75)))
            .frame(width: Design.symbolSize, height: Design.symbolSize)
            .background(isActive ? AnyShapeStyle(.tint) : contrast == .increased ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.quinary), in: .circle)
            .accessibilityHidden(true)
    }
}
