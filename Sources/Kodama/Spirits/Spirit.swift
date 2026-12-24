import SwiftUI

/// How a spirit holds itself.
struct SpiritPose: Equatable {
    /// Where it looks, in radians: how far its head is turned to the right and tipped down.
    /// Half a turn and you see its back.
    var turn = 0.0
    var tip = 0.0
    /// 1 with its eyes open, 0 asleep.
    var wakefulness = 1.0
    /// How far its lids are up while it's awake, 0 to 1. Only the eyes change with it.
    var lids = 1.0
    /// How far it's lit by the warm light, 0 to 1.
    var warmth = 0.0
}

extension SpiritPose: Animatable {
    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, AnimatablePair<Double, Double>>> {
        get { AnimatablePair(AnimatablePair(turn, tip), AnimatablePair(wakefulness, AnimatablePair(lids, warmth))) }
        set {
            turn = newValue.first.first
            tip = newValue.first.second
            wakefulness = newValue.second.first
            lids = newValue.second.second.first
            warmth = newValue.second.second.second
        }
    }
}

/// A wooden spirit, standing on the middle of its bottom edge. The body is a picture; the eyes
/// are placed on it as they'd sit on a turned head, so it can look around, blink and sleep.
struct Spirit: View, Animatable {
    let shape: SpiritShape
    /// Points for each unit the spirits were modelled in.
    let unit: CGFloat
    var pose = SpiritPose()
    /// How far it's off the ground, in the same units. Its shadow stays behind and fades.
    var height = 0.0

    nonisolated var animatableData: SpiritPose.AnimatableData {
        get { pose.animatableData }
        set { pose.animatableData = newValue }
    }

    var body: some View {
        let side = shape.side * unit
        ZStack {
            Art.spirit(shape, .cool, size: side)
                .resizable()
            if pose.warmth > 0 {
                Art.spirit(shape, .warm, size: side)
                    .resizable()
                    .opacity(pose.warmth)
            }
        }
        .frame(width: side, height: side)
        .saturation(0.55 + 0.45 * pose.wakefulness)
        .brightness(-0.12 * (1 - pose.wakefulness))
        .overlay { eye(left: true) }
        .overlay { eye(left: false) }
        .background(alignment: .top) {
            SpiritShadow(shape: shape, unit: unit, height: height)
                .offset(y: (shape.ground * shape.side + height) * unit - shape.width * unit * 0.15)
        }
        .frame(width: shape.width * unit, height: shape.ground * side, alignment: .top)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func eye(left: Bool) -> some View {
        let rest = asin(shape.eyeSpread / shape.headRadius)
        let angle = (left ? -rest : rest) + pose.turn
        if cos(angle) > 0.05 {
            let radius = shape.eyeRadius * unit
            let openness = max(pose.wakefulness * pose.lids, 0)
            ZStack {
                Art.eye
                    .resizable()
                    .frame(width: 2 * radius, height: 2.3 * radius * openness)
                    .opacity(openness > 0.2 ? 1 : 0)
                ClosedEye()
                    .stroke(Color(red: 0.07, green: 0.06, blue: 0.05), style: StrokeStyle(lineWidth: 0.5 * radius, lineCap: .round))
                    .frame(width: 2.1 * radius, height: 0.75 * radius)
                    .opacity(openness > 0.2 ? 0 : 1)
            }
            .scaleEffect(x: cos(angle) / cos(rest))
            .offset(
                x: shape.headRadius * sin(angle) * unit,
                y: (shape.eyeLine - 0.5) * shape.side * unit + shape.headRadius * sin(pose.tip) * unit)
        }
    }

}

/// What a spirit leaves on the ground, fainter the higher it is.
struct SpiritShadow: View {
    let shape: SpiritShape
    let unit: CGFloat
    var height = 0.0

    var body: some View {
        let size = CGSize(width: shape.width * unit * 1.15, height: shape.width * unit * 0.3)
        Ellipse()
            .fill(RadialGradient(colors: [.black.opacity(0.55), .black.opacity(0)], center: .center, startRadius: 0, endRadius: 0.5))
            .frame(width: 1, height: 1)
            .scaleEffect(x: size.width, y: size.height)
            .frame(width: size.width, height: size.height)
            .opacity(max(1 - height / 3, 0))
    }
}

/// A lash: the curve of a shut eye.
private struct ClosedEye: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY * 2 - rect.minY))
        }
    }
}
