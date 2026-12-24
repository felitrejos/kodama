import Testing

struct ReleaseNotesTests {
    @Test func eachBulletIsOneItemWithItsWrappedLines() {
        let notes = """
            A new panel.

            - Every speaker is a spirit
              in a clearing.
            - App volumes moved.

            Coming from Kodo, your settings stay.
            """
        #expect(ReleaseNotes.items(in: notes) == ["Every speaker is a spirit in a clearing.", "App volumes moved."])
    }
}
