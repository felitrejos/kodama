import SwiftUI
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct WalkthroughTests {
    /// Plays a scene in a panel that isn't on screen until the sample model shows it.
    private func play(_ scene: Tour.Scene, until isShown: (KodamaModel) -> Bool) async throws {
        let tour = Tour()
        let host = NSHostingView(rootView: TourPanelView(tour: tour, height: 392))
        host.frame = NSRect(x: 0, y: 0, width: Design.menuWidth, height: 440)
        #expect(!isShown(tour.model))
        tour.play(scene)
        while !isShown(tour.model) {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
        tour.stop()
    }

    @Test func wakesASpeaker() async throws {
        try await play(.speakers) { $0.rooms.playingSet == ["laptop", "shelf", "buds"] }
    }

    @Test func turnsASpeakerDown() async throws {
        try await play(.speakers) { model in model.devices.outputs.contains { $0.uid == "shelf" && model.rooms.volume(for: $0) == 0.25 } }
    }

    @Test func hidesASpeaker() async throws {
        try await play(.speakerMenu) { $0.devices.hiddenOutputs.map(\.uid) == ["screen"] }
    }

    @Test func turnsAnAppDown() async throws {
        try await play(.apps) { model in model.mixer.apps.contains { $0.name == "Music" && abs(model.mixer.sliderValue(for: $0) - 0.3) < 0.001 } }
    }

    @Test func sendsAnAppToOneSpeaker() async throws {
        try await play(.appMenu) { $0.store.settings.appRoutes.values.contains("buds") }
    }

    @Test func everyPagePlaysItsScene() {
        let guide = Guide {}
        for page in Walkthrough.Page.allCases.dropFirst() {
            guide.next()
            #expect(guide.page == page)
            #expect(guide.tour.showsApps == (page == .appMenu))
        }
        guide.tour.stop()
    }
}
