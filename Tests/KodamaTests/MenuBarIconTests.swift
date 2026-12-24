import AppKit
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MenuBarIconTests {
    @Test func mutedPutsTheSpiritToSleep() throws {
        let images = try [false, true].map { muted in
            let icon = MenuBarIcon()
            icon.show(muted: muted, redRope: false)
            let image = try #require(icon.image)
            #expect(image.isTemplate)
            return image.tiffRepresentation
        }
        #expect(images[0] != images[1])
    }
}
