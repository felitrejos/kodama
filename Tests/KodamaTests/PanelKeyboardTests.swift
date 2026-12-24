import AppKit
import SwiftUI
import Testing

/// The panel from the keyboard, with real key presses sent to a key window.
@MainActor
@Suite(.timeLimit(.minutes(1)), .serialized)
struct PanelKeyboardTests {
    private let speakers = PreviewData.speakers

    @Test func downThenRightTurnsTheFirstSpeakerUp() async throws {
        let model = PreviewData.model()
        let panel = try await show(model)
        defer { panel.orderOut(nil) }
        try panel.press(.down)
        try panel.press(.right)
        #expect(try abs(#require(model.rooms.volume(for: speakers)) - 0.65) < 0.0001)
    }

    @Test func returnTakesTheHighlightedSpeakersTickOff() async throws {
        let model = PreviewData.model()
        let panel = try await show(model)
        defer { panel.orderOut(nil) }
        try panel.press(.down)
        try panel.press(.return)
        #expect(!model.rooms.isTicked(speakers))
    }

    @Test func returnWithNothingHighlightedDoesNothing() async throws {
        let model = PreviewData.model()
        let panel = try await show(model)
        defer { panel.orderOut(nil) }
        try panel.press(.return)
        #expect(model.rooms.isTicked(speakers))
    }

    @Test func aHiddenAppComesBackFromTheEndOfTheAppsList() async throws {
        let model = PreviewData.model()
        let dia = try #require(model.mixer.visibleApps.first)
        model.mixer.hide(dia)
        let panel = try await show(model)
        defer { panel.orderOut(nil) }
        for _ in 0..<(model.devices.listedOutputs.count + 2) {
            try panel.press(.down)
        }
        try panel.press(.return)
        try await Task.sleep(for: .milliseconds(500))
        for _ in 0..<(model.mixer.visibleApps.count + 2) {
            try panel.press(.down)
        }
        try panel.press(.return)
        try panel.press(.down)
        try panel.press(.return)
        #expect(model.mixer.visibleApps.contains(dia))
    }

    @Test func theKeysSkipAnAwaySpeakerWhoseTickCannotComeOff() async throws {
        var settings = PreviewData.settings
        settings.ticks = ["airpods"]
        settings.speakerNames = ["airpods": PreviewData.airPods.name]
        let model = KodamaModel(previewOutputs: [speakers, PreviewData.klipsch], apps: PreviewData.apps, settings: settings, defaultOutputID: PreviewData.klipsch.id)
        let dia = try #require(model.mixer.visibleApps.first)
        let panel = try await show(model)
        defer { panel.orderOut(nil) }
        for _ in 0..<(model.devices.listedOutputs.count + 1) {
            try panel.press(.down)
        }
        try panel.press(.return)
        try await Task.sleep(for: .milliseconds(500))
        for key in [Key.down, .down, .return] {
            try panel.press(key)
        }
        #expect(model.mixer.isMuted(dia))
    }

    @Test func escapeInAppsGoesBackToTheSpeakers() async throws {
        let model = PreviewData.model()
        var closed = false
        let panel = try await show(model)
        panel.closes = { closed = true }
        defer { panel.orderOut(nil) }
        for _ in 0..<(model.devices.listedOutputs.count + 2) {
            try panel.press(.down)
        }
        try panel.press(.return)
        try await Task.sleep(for: .milliseconds(500))
        try panel.press(.escape)
        try await Task.sleep(for: .milliseconds(500))
        #expect(!closed)
        for key in [Key.down, .return] {
            try panel.press(key)
        }
        #expect(!model.rooms.isTicked(speakers))
    }

    @Test func escapeCloses() async throws {
        var closed = false
        let panel = try await show(PreviewData.model())
        panel.closes = { closed = true }
        defer { panel.orderOut(nil) }
        try panel.press(.escape)
        #expect(closed)
    }

    /// Shows the panel beside the pointer, never under it, so hover can't move the highlight.
    private func show(_ model: KodamaModel) async throws -> Panel {
        let panel = Panel()
        panel.contentView = NSHostingView(rootView: MenuContent(model: model).frame(width: Design.menuWidth))
        panel.setContentSize(CGSize(width: Design.menuWidth, height: 500))
        panel.setFrameOrigin(NSPoint(x: NSEvent.mouseLocation.x + 50, y: NSEvent.mouseLocation.y + 50))
        panel.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(300))
        let deadline = ContinuousClock.now + .seconds(5)
        while !panel.isKeyWindow || panel.firstResponder === panel, .now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        return panel
    }
}
