import SwiftUI

/// Brings in the spirit of a speaker that just connected: it peeks in upside down from the top
/// of the clearing, then drops onto its place.
struct Arrival: ViewModifier {
    let shape: SpiritShape
    let unit: CGFloat
    /// How far the top of the clearing is above its foot.
    let ceiling: CGFloat
    /// Whether the spirit is still in the air. One that isn't from the start stays where it is.
    @Binding var isAloft: Bool

    @State private var starts = false

    /// When it lets go of the top, and how long it falls, in seconds.
    private static let start = 1.24
    private static let duration = 0.28

    func body(content: Content) -> some View {
        let height = shape.height * unit
        let hidden = ceiling + 12
        let peeking = ceiling - 0.6 * height
        content
            .keyframeAnimator(initialValue: isAloft ? Fall(rise: hidden, roll: .pi) : Fall(), trigger: starts) { spirit, fall in
                spirit
                    .scaleEffect(x: 1 + 0.7 * fall.squash, y: 1 - fall.squash, anchor: .bottom)
                    .rotationEffect(.radians(fall.roll), anchor: shape.middle)
                    .offset(y: -fall.rise)
            } keyframes: { _ in
                KeyframeTrack(\.rise) {
                    LinearKeyframe(hidden, duration: 0.25)
                    SpringKeyframe(peeking, duration: 0.85, spring: SwiftUI.Spring(duration: 0.4, bounce: 0.3))
                    CubicKeyframe(peeking + 0.12 * height, duration: 0.14)
                    LinearKeyframe(0, duration: Self.duration, timingCurve: .easeIn)
                    LinearKeyframe(0.14 * height, duration: 0.1, timingCurve: .easeOut)
                    LinearKeyframe(0, duration: 0.1, timingCurve: .easeIn)
                }
                KeyframeTrack(\.roll) {
                    LinearKeyframe(.pi, duration: Self.start)
                    LinearKeyframe(0, duration: Self.duration, timingCurve: .easeOut)
                }
                KeyframeTrack(\.squash) {
                    LinearKeyframe(0, duration: Self.start + Self.duration)
                    CubicKeyframe(0.16, duration: 0.05)
                    CubicKeyframe(-0.04, duration: 0.08)
                    CubicKeyframe(0, duration: 0.07)
                    CubicKeyframe(0.07, duration: 0.05)
                    SpringKeyframe(0, duration: 0.4, spring: .bouncy)
                }
            }
            .task {
                guard isAloft else {
                    return
                }
                starts = true
                try? await Task.sleep(for: .seconds(Self.start + Self.duration))
                isAloft = false
            }
    }

    private struct Fall {
        var rise: CGFloat = 0
        /// How far it's turned over, in radians.
        var roll = 0.0
        /// Pressed down above 0, stretched below.
        var squash = 0.0
    }
}
