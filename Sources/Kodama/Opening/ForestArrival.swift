import SwiftUI

/// The clearing rolling in over the desktop: mist bursts from where the spirit landed, and the
/// forest is there once it has passed.
struct ForestArrival: View {
    let warmth: Double
    /// 0 with nothing there yet, 1 with the forest in place.
    let progress: Double
    /// Where the spirit landed.
    let origin: CGPoint

    var body: some View {
        if progress >= 1 {
            ClearingBackdrop(warmth: warmth)
        } else if progress == 0 {
            // Its picture takes a moment to load, which would show as the spirit lands.
            ClearingBackdrop().hidden()
        } else {
            // It rushes out and slows down, as a blast of air does.
            let spread = 1 - pow(1 - progress, 2.6)
            GeometryReader { geometry in
                let size = geometry.size
                let front = Self.overshoot * hypot(max(origin.x, size.width - origin.x), max(origin.y, size.height - origin.y)) * spread
                ClearingBackdrop(warmth: warmth)
                    .scaleEffect(1 + 0.16 * (1 - spread), anchor: UnitPoint(x: origin.x / size.width, y: origin.y / size.height))
                    .mask {
                        Canvas { context, _ in
                            // Short of the mist's own edge, so the dark trees don't rim it.
                            billow(to: front * 0.86, color: .black, in: &context)
                            context.fill(circle(origin, front * 0.76), with: .radialGradient(Self.soft(.black, solid: 0.75), center: origin, startRadius: 0, endRadius: front * 0.76))
                        }
                    }
                    .overlay {
                        Canvas { context, _ in
                            let mist = Color(red: 0.72, green: 0.79, blue: 0.74).opacity(pow(1 - progress, 1.2))
                            // It hangs thinner and thinner behind the front.
                            let trail = Gradient(stops: [
                                .init(color: mist.opacity(0.1), location: 0), .init(color: mist.opacity(0.35), location: 0.45),
                                .init(color: mist.opacity(0.8), location: 0.8), .init(color: mist.opacity(0), location: 1),
                            ])
                            context.fill(circle(origin, front), with: .radialGradient(trail, center: origin, startRadius: 0, endRadius: front))
                            billow(to: front, color: mist.opacity(0.4), in: &context)
                        }
                    }
            }
            .accessibilityHidden(true)
        }
    }

    /// Enough for the solid middle to reach every corner.
    private static let overshoot = 1.5

    private func billow(to front: CGFloat, color: Color, in context: inout GraphicsContext) {
        for puff in Self.puffs {
            let center = CGPoint(x: origin.x + cos(puff.angle) * front * puff.distance, y: origin.y + sin(puff.angle) * front * puff.distance)
            let radius = front * puff.size
            context.fill(circle(center, radius), with: .radialGradient(Self.soft(color, solid: 0.1), center: center, startRadius: 0, endRadius: radius))
        }
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private static func soft(_ color: Color, solid: Double) -> Gradient {
        Gradient(stops: [.init(color: color, location: 0), .init(color: color, location: solid), .init(color: color.opacity(0), location: 1)])
    }

    private struct Puff {
        let angle, distance, size: Double
    }

    /// Evenly around, each a little off, so the edge billows without gaps.
    private static let puffs = (0..<34).map { index in
        let wobble = sin(Double(index) * 12.9898) * 43_758.5453
        let chance = wobble - wobble.rounded(.down)
        return Puff(angle: (Double(index) + 0.7 * chance) / 34 * 2 * .pi, distance: 0.7 + 0.22 * chance, size: 0.2 + 0.16 * (1 - chance))
    }
}
