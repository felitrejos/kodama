import AppKit
import Sprue
import Testing

@MainActor
struct SettingsWindowTests {
    /// A speaker's page waits for its pictures, which take seconds to read on a Mac without a
    /// hardware decoder, such as CI's.
    init() async {
        for speaker in PreviewData.model().knownSpeakers {
            await Art.prepare(DressingRoom.pictures(speaker.shape, look: Look()))
        }
    }

    @Test func customizesTheSpiritYouPickAndSwipesBackToWhereYouWere() async throws {
        let model = PreviewData.model()
        for index in 1...10 {
            model.store.settings.speakerNames["away \(index)"] = "Speaker \(index)"
            model.store.settings.appRoutes["app \(index)"] = "away \(index)"
        }
        weak var input: SwipeInput?
        do {
            let window = GlassWindow(size: SettingsView.size, content: SettingsView(model: model, updates: Snapshots.NoUpdates(), playWelcome: {}, pane: .speakers))
            window.orderFront(nil)
            input = window.swipes
            try await press("Speaker 9, not connected", in: window)
            try await wait { frame(of: "Speaker 9, not connected", in: window).map(window.frame.contains) == true }
            #expect((1...10).allSatisfy { value(of: "Customize Speaker \($0)", in: window) == "Not connected" })
            try await press("Klipsch KD-400, connected", in: window)
            #expect(find("Klipsch KD-400, connected", in: window)?.isAccessibilitySelected?() == true)
            let lit = model.knownSpeakers.filter { find("Customize \($0.name)", in: window)?.isAccessibilitySelected?() == true }
            #expect(lit.map(\.name) == ["Klipsch KD-400"], "Only the row whose spirit is in the light")
            page(in: window)?.contentView.scroll(to: NSPoint(x: 0, y: 120))
            try await press("Customize Klipsch KD-400", in: window)
            try await wait { showsPage(window) }
            try rename(to: "Shelf", in: window)
            try await press("Wood: cherry", in: window)
            try #require(views(GlassSwitch.self, in: window).first { $0.accessibilityLabel() == "Show in the menu bar" }).performClick(nil)
            #expect(model.store.settings.hiddenOutputs.contains("klipsch"))
            #expect(model.store.settings.looks == ["klipsch": Look(name: "Shelf", wood: .cherry)])

            window.scroll(.began, x: 10)
            window.scroll(.changed, x: 300)
            window.scroll(.ended, x: 0)
            try await wait { !showsPage(window) }
            try await wait { find("Customize Shelf", in: window) != nil }
            #expect(value(of: "Customize Shelf", in: window) == "Hidden")
            #expect(page(in: window)?.contentView.bounds.minY == 120)
            window.close()
        }
        try await wait { input == nil }
    }

    @Test func forgettingASpeakerClosesItsPage() async throws {
        let model = PreviewData.model()
        model.store.settings.speakerNames["den"] = "Den Speaker"
        model.store.settings.appRoutes["Music"] = "den"
        let window = GlassWindow(size: SettingsView.size, content: SettingsView(model: model, updates: Snapshots.NoUpdates(), playWelcome: {}, pane: .speakers, dressed: "den"))
        window.orderFront(nil)
        defer { window.close() }
        try await press("Forget Den Speaker", in: window)
        #expect(model.knownSpeakers.contains { $0.id == "den" }, "It goes once its page has slid away")
        try await wait { !showsPage(window) && find("Customize MacBook Pro Speakers", in: window) != nil }
        try await wait { !model.knownSpeakers.contains { $0.id == "den" } }
    }

    @Test func aSpeakerThatLeavesAndReturnsDoesntReopenItsPage() async throws {
        var settings = PreviewData.settings
        settings.showsMusicSpeakers = true
        let model = KodamaModel(previewOutputs: [PreviewData.speakers], apps: [], settings: settings, defaultOutputID: PreviewData.speakers.id, music: PreviewData.music)
        await model.music.look()
        let window = GlassWindow(size: SettingsView.size, content: SettingsView(model: model, updates: Snapshots.NoUpdates(), playWelcome: {}, pane: .speakers, dressed: "homepod"))
        window.orderFront(nil)
        defer { window.close() }
        try await wait { showsPage(window) }
        #expect(find("Forget Bedroom", in: window) == nil)
        model.music.setOn(false)
        try await wait { !showsPage(window) }
        model.music.setOn(true)
        await model.music.look()
        try await wait { find("Customize Bedroom", in: window) != nil }
        #expect(!showsPage(window))
    }

    @Test func aSpeakersPageOpensOnlyWhereItWasAskedFor() async throws {
        let model = PreviewData.model()
        let window = GlassWindow(size: SettingsView.size, content: SettingsView(model: model, updates: Snapshots.NoUpdates(), playWelcome: {}, pane: .speakers))
        window.orderFront(nil)
        defer { window.close() }
        let speakers = CGPoint(x: 63, y: 110), general = CGPoint(x: 63, y: 72), firstRow = CGPoint(x: 552, y: 258)
        try await wait { !views(NSScrollView.self, in: window).isEmpty }

        click(firstRow, in: window)
        try await wait { showsPage(window) }
        try rename(to: "Den", in: window)
        try await wait { model.store.settings.looks.values.map(\.name) == ["Den"] }
        window.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53)!)
        try await wait { !showsPage(window) }

        click(firstRow, in: window)
        try await wait { showsPage(window) }
        click(general, in: window)
        try await wait { !showsPage(window) }

        click(speakers, in: window)
        try await Task.sleep(for: .milliseconds(500))
        try #require(!showsPage(window))
        click(firstRow, in: window)
        await Task.yield()
        click(general, in: window)
        try await Task.sleep(for: .milliseconds(600))
        #expect(!showsPage(window), "The section chosen last wins")
    }

    /// Only a speaker's page has a field, for its name.
    private func showsPage(_ window: NSWindow) -> Bool {
        !views(NSTextField.self, in: window).isEmpty
    }

    private func rename(to name: String, in window: NSWindow) throws {
        let field = try #require(views(NSTextField.self, in: window).first)
        window.makeFirstResponder(field)
        try #require(field.currentEditor() as? NSTextView).insertText(name, replacementRange: NSRange(location: 0, length: 0))
    }

    /// Presses what VoiceOver knows by `label`. Test clicks only reach buttons.
    private func press(_ label: String, in window: NSWindow, at location: SourceLocation = #_sourceLocation) async throws {
        try await wait(at: location) { find(label, in: window) != nil }
        #expect(find(label, in: window)?.accessibilityPerformPress?() == true)
    }

    private func value(of label: String, in window: NSWindow) -> String? {
        (find(label, in: window) as? NSObject)?.value(forKey: "accessibilityValue") as? String
    }

    /// On the screen.
    private func frame(of label: String, in window: NSWindow) -> NSRect? {
        (find(label, in: window) as? NSObject)?.value(forKey: "accessibilityFrame") as? NSRect
    }

    private func find(_ label: String, in window: NSWindow) -> AnyObject? {
        func search(_ element: AnyObject) -> AnyObject? {
            if element.accessibilityLabel?() == label {
                return element
            }
            return (element.accessibilityChildren?() ?? []).lazy.compactMap { search($0 as AnyObject) }.first
        }
        // SwiftUI describes a window only once something asks for it, as VoiceOver does.
        NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true, with: "AXEnhancedUserInterface")
        return search(window.contentView!)
    }

    /// `point` is from the window's top left.
    private func click(_ point: CGPoint, in window: NSWindow) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let location = NSPoint(x: point.x, y: window.frame.height - point.y)
            window.sendEvent(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
        }
    }

    private func page(in window: NSWindow) -> NSScrollView? {
        views(NSScrollView.self, in: window).first
    }

    private func views<View: NSView>(_ type: View.Type, in window: NSWindow) -> [View] {
        func search(_ view: NSView) -> [View] {
            (view as? View).map { [$0] } ?? view.subviews.flatMap(search)
        }
        return search(window.contentView!)
    }

    private func wait(at location: SourceLocation = #_sourceLocation, until isDone: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !isDone() {
            try #require(ContinuousClock.now < deadline, sourceLocation: location)
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

extension NSWindow {
    /// Moves two fingers on it, `x` points to the right.
    func scroll(_ phase: NSEvent.Phase, x: Int) {
        /// Where a scroll says that it follows the fingers, which CoreGraphics has no name for.
        let inverted = CGEventField(rawValue: 137)!
        let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: Int32(x), wheel3: 0)!
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase == .began ? 1 : phase == .changed ? 2 : 4)
        event.setIntegerValueField(inverted, value: 1)
        sendEvent(NSEvent(cgEvent: event)!)
    }
}
