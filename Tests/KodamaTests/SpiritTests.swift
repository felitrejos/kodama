import SwiftUI
import Testing

@MainActor
struct SpiritTests {
    @Test func blinkingOnlyMovesTheEyes() throws {
        let open = try picture(SpiritPose()), blinking = try picture(SpiritPose(lids: 0.08))
        #expect(open != blinking)
        // Its foot and rope, below the eyes.
        let below = open.count * 3 / 4
        #expect(open[below...] == blinking[below...])
    }

    private func picture(_ pose: SpiritPose) throws -> Data {
        let image = try #require(ImageRenderer(content: Spirit(shape: .laptop, unit: 40, pose: pose)).cgImage)
        return try #require(image.dataProvider?.data) as Data
    }
}
