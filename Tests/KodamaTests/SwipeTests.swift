import AppKit
import Testing

@MainActor
struct SwipeTests {
    @Test(arguments: [true, false]) func followsTheFingersAndGoesBackPastHalfway(natural: Bool) {
        let hand = Hand(natural: natural)
        hand.scroll(.began, x: 10)
        hand.scroll(.changed, x: 80)
        #expect(hand.swipe.progress == 0.25 && hand.taps == 0)
        hand.scroll(.changed, x: 108)
        #expect(hand.swipe.progress == 0.55 && hand.taps == 1)
        hand.scroll(.ended)
        #expect(hand.swipe.progress == nil && hand.backs == 1 && hand.passed.isEmpty)
        hand.scroll([], x: 40, coasting: true)
        #expect(hand.passed.isEmpty, "What it coasts on after doesn't scroll the page")
        hand.scroll([], y: 40)
        #expect(hand.passed == [[]], "A mouse wheel still does")
    }

    @Test(arguments: [(100, NSEvent.Phase.ended), (300, .cancelled)])
    func staysWhenLetGoEarlyOrCancelled(x: Int, end: NSEvent.Phase) {
        let hand = Hand()
        hand.scroll(.began, x: x)
        hand.scroll(end)
        #expect(hand.swipe.progress == nil && hand.backs == 0)
    }

    @Test func handsAScrollBackWholeOnceItIsntASwipe() {
        let hand = Hand()
        hand.scroll(.mayBegin)
        hand.scroll(.began, x: 1, y: 1)
        #expect(hand.passed.isEmpty)
        hand.scroll(.changed, x: 2, y: 9)
        hand.scroll(.changed, x: 300)
        hand.scroll(.ended)
        #expect(hand.passed == [.mayBegin, .began, .changed, .changed, .ended])
        #expect(hand.swipe.progress == nil && hand.backs == 0)
    }

    @Test func leavesEveryScrollAloneWithNothingToGoBackTo() {
        let hand = Hand()
        hand.canGoBack = false
        hand.scroll(.began, x: 300)
        hand.scroll(.ended)
        #expect(hand.passed == [.began, .ended] && hand.swipe.progress == nil && hand.backs == 0)
    }
}

@MainActor
struct SettingsWindowTests {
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

            window.sendEvent(Hand.scroll(.began, x: 10))
            window.sendEvent(Hand.scroll(.changed, x: 300))
            window.sendEvent(Hand.scroll(.ended, x: 0))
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

/// Two fingers on a page 360 points wide.
@MainActor
final class Hand {
    /// Where a scroll says whether it follows the fingers, which CoreGraphics has no name for.
    private static let inverted = CGEventField(rawValue: 137)!

    var canGoBack = true
    private let natural: Bool
    private(set) var taps = 0
    private(set) var backs = 0
    private(set) var passed: [NSEvent.Phase] = []
    private(set) lazy var swipe = Swipe(width: 360) { [unowned self] in taps += 1 }

    init(natural: Bool = true) {
        self.natural = natural
    }

    func scroll(_ phase: NSEvent.Phase, x: Int = 0, y: Int = 0, coasting: Bool = false) {
        let event = Self.scroll(phase, x: natural ? x : -x, y: y, natural: natural, coasting: coasting)
        passed += swipe.follow(event, canGoBack: canGoBack) { backs += 1 }.map(\.phase)
    }

    static func scroll(_ phase: NSEvent.Phase, x: Int, y: Int = 0, natural: Bool = true, coasting: Bool = false) -> NSEvent {
        let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(y), wheel2: Int32(x), wheel3: 0)!
        let phases: [NSEvent.Phase.RawValue: Int64] = [
            NSEvent.Phase.began.rawValue: 1, NSEvent.Phase.changed.rawValue: 2, NSEvent.Phase.ended.rawValue: 4,
            NSEvent.Phase.cancelled.rawValue: 8, NSEvent.Phase.mayBegin.rawValue: 128,
        ]
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phases[phase.rawValue] ?? 0)
        event.setIntegerValueField(Self.inverted, value: natural ? 1 : 0)
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: coasting ? 2 : 0)
        return NSEvent(cgEvent: event)!
    }
}
