import SwiftUI

/// The clearing in the forest where the spirits stand.
struct ClearingBackdrop: View {
    var light = Art.Light.cool
    var warmth = 0.0

    var body: some View {
        Color.black
            .overlay(alignment: .bottom) {
                GeometryReader { geometry in
                    ZStack {
                        picture(light, size: geometry.size)
                        if warmth > 0 {
                            picture(.warm, size: geometry.size)
                                .opacity(warmth)
                        }
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }

    private func picture(_ light: Art.Light, size: CGSize) -> some View {
        Art.image(.clearing(light, size: max(size.width, size.height * 1.6)))
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: size.height, alignment: .bottom)
    }
}

/// Where spirits standing side by side go: centred, as big as `unit` allows and smaller when
/// they wouldn't fit.
struct SpiritRow {
    let unit: CGFloat
    /// The middle of each spirit along the row, in the order given.
    let centers: [CGFloat]

    static let spacing = 0.25

    /// - Parameter anchor: The spirit that stands at 0, for a row with no width of its own.
    init(_ shapes: [SpiritShape], width: CGFloat, unit: CGFloat, spacing: Double = Self.spacing, centeredOn anchor: Int? = nil) {
        let length = Self.length(of: shapes, spacing: spacing)
        let fitted = min(unit, width / max(length, 1))
        var x = width.isFinite ? (width - length * fitted) / 2 : 0
        self.unit = fitted
        let centers = shapes.map { shape in
            defer { x += (shape.width + spacing) * fitted }
            return x + shape.width * fitted / 2
        }
        self.centers = centers.map { $0 - (anchor.map { centers[$0] } ?? 0) }
    }

    /// How long the row is, in the units the spirits were modelled in.
    static func length(of shapes: [SpiritShape], spacing: Double = Self.spacing) -> Double {
        shapes.reduce(0) { $0 + $1.width } + spacing * Double(max(shapes.count - 1, 0))
    }
}
