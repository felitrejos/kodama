import SwiftUI

/// A spirit that blinks now and then, looks where it's told and hops when it's knocked on.
struct LivingSpirit: View {
    let shape: SpiritShape
    let unit: CGFloat
    var look = Look()
    var isAwake = true
    /// What it looks at, from between its eyes, in points; nil looks at you.
    var target: CGPoint?
    var showsBack = false
    /// It hops each time this goes up.
    var knocks = 0
    /// How far it has turned around itself, in radians.
    var spin = 0.0
    /// How far it's held off the ground, in the spirits' units.
    var height = 0.0

    @State private var blinks = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Spirit(shape: shape, unit: unit, look: look, pose: pose, height: height)
            .animation(.spring(duration: 0.45, bounce: 0.2), value: isAwake)
            .animation(.spring(duration: 0.35, bounce: 0.1), value: target)
            .animation(.spring(duration: 0.7, bounce: 0.15), value: showsBack)
            .animation(.easeInOut(duration: 0.08), value: blinks)
            .keyframeAnimator(initialValue: Hop(), trigger: reduceMotion ? 0 : knocks) { spirit, hop in
                spirit
                    .scaleEffect(x: 1 + hop.squash * 0.7, y: 1 - hop.squash, anchor: .bottom)
                    .offset(y: -hop.height * unit)
            } keyframes: { _ in
                KeyframeTrack(\.squash) {
                    CubicKeyframe(0.11, duration: 0.07)
                    CubicKeyframe(-0.06, duration: 0.09)
                    CubicKeyframe(0, duration: 0.14)
                    CubicKeyframe(0.07, duration: 0.09)
                    SpringKeyframe(0, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.height) {
                    LinearKeyframe(0, duration: 0.09)
                    CubicKeyframe(0.75, duration: 0.13)
                    CubicKeyframe(0, duration: 0.13)
                }
            }
            .task(id: isAwake) {
                while isAwake, !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(.random(in: 2...7)))
                    blinks = true
                    try? await Task.sleep(for: .milliseconds(90))
                    blinks = false
                }
            }
    }

    private var pose: SpiritPose {
        var pose = SpiritPose(wakefulness: isAwake ? 1 : 0, lids: blinks ? 0.08 : 1)
        if let target, isAwake {
            // Far things turn the head as far as it goes; near ones only a little.
            let reach = 5 * unit
            pose.turn = 0.5 * tanh(target.x / reach)
            pose.tip = 0.28 * tanh(target.y / reach)
        }
        if showsBack {
            pose.turn = .pi
        }
        pose.turn += spin
        return pose
    }

    private struct Hop {
        var height = 0.0
        /// Pressed down above 0, stretched below.
        var squash = 0.0
    }
}
