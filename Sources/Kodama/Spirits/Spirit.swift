import SwiftUI

/// How a spirit holds itself.
struct SpiritPose: Equatable {
    /// Where it looks, in radians: how far its head is turned to the right and tipped down.
    /// Half a turn and you see its back.
    var turn = 0.0
    var tip = 0.0
    /// 1 with its eyes open, 0 asleep.
    var wakefulness = 1.0
    /// How far it's lit by the warm light, 0 to 1.
    var warmth = 0.0
}

extension SpiritPose: Animatable {
    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { AnimatablePair(AnimatablePair(turn, tip), AnimatablePair(wakefulness, warmth)) }
        set {
            turn = newValue.first.first
            tip = newValue.first.second
            wakefulness = newValue.second.first
            warmth = newValue.second.second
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
        .background(alignment: .top) { shadow }
        .frame(width: shape.width * unit, height: shape.ground * side, alignment: .top)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func eye(left: Bool) -> some View {
        let rest = asin(shape.eyeSpread / shape.headRadius)
        let angle = (left ? -rest : rest) + pose.turn
        if cos(angle) > 0.05 {
            let radius = shape.eyeRadius * unit
            let openness = max(pose.wakefulness, 0)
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

    private var shadow: some View {
        Ellipse()
            .fill(RadialGradient(colors: [.black.opacity(0.55), .black.opacity(0)], center: .center, startRadius: 0, endRadius: 0.5))
            .frame(width: 1, height: 1)
            .scaleEffect(x: shape.width * unit * 1.15, y: shape.width * unit * 0.3)
            .offset(y: (shape.ground * shape.side + height) * unit)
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
