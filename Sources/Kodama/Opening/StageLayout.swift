import CoreGraphics

/// Where things stand on the opening's stage, which fills the screen.
struct StageLayout {
    /// Where the spirits stand, and where the ground meets the mist, down the stage.
    private static let floor = 0.84
    private static let horizon = 0.70

    let size: CGSize
    /// Points for each unit the spirits were modelled in.
    let unit: CGFloat

    /// - Parameter reach: How far to each side the spirits stand, in their units.
    init(size: CGSize, reach: Double) {
        self.size = size
        unit = min(size.height * 0.066, size.width * 0.44 / reach)
    }

    var floor: CGFloat {
        size.height * Self.floor
    }

    /// How high the top of the screen is above the floor, in the spirits' units.
    var ceiling: Double {
        floor / unit
    }

    /// Where the feet of a spirit go, and how big it looks, `distance` of the way to the trees.
    func foot(x: Double, distance: Double) -> (point: CGPoint, scale: CGFloat) {
        // Things halve in size each time they're twice as far.
        let scale = 1 / (1 + 2.6 * distance)
        return (
            CGPoint(x: size.width / 2 + x * unit * (0.55 + 0.45 * scale), y: size.height * (Self.horizon + (Self.floor - Self.horizon) * scale)),
            scale
        )
    }
}
