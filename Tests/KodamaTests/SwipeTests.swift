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
    @Test func swipesBackToTheListWhereItWasAndLetsGoOnClosing() async throws {
        let model = PreviewData.model()
        for index in 1...10 {
            model.store.settings.speakerNames["away \(index)"] = "Speaker \(index)"
            model.store.settings.appRoutes["app \(index)"] = "away \(index)"
        }
        weak var input: SwipeInput?
        do {
            let window = GlassWindow(size: SettingsView.size, content: SettingsView(model: model, updates: Snapshots.NoUpdates(), playWelcome: {}, pane: .speakers, dressed: "klipsch"))
            window.orderFront(nil)
            input = window.swipes
            try await wait { window.swipes.follow != nil && !scrollViews(in: window).isEmpty }
            window.sendEvent(Hand.scroll(.began, x: 10))
            window.sendEvent(Hand.scroll(.changed, x: 100))
            try await wait { scrollViews(in: window).count == 2 }
            let list = try #require(scrollViews(in: window).max { $0.documentView!.frame.height < $1.documentView!.frame.height })
            list.contentView.scroll(to: NSPoint(x: 0, y: 120))
            window.sendEvent(Hand.scroll(.ended, x: 0))
            try await Task.sleep(for: .milliseconds(700))
            window.sendEvent(Hand.scroll(.began, x: 10))
            window.sendEvent(Hand.scroll(.changed, x: 300))
            window.sendEvent(Hand.scroll(.ended, x: 0))
            try await wait { scrollViews(in: window).count == 1 && scrollViews(in: window)[0].documentView!.frame.height > window.frame.height }
            #expect(scrollViews(in: window)[0].contentView.bounds.minY == 120)
            window.close()
        }
        try await wait { input == nil }
    }

    @Test func aSpeakersPageOpensOnlyWhereItWasAskedFor() async throws {
        let model = PreviewData.model()
        let window = GlassWindow(size: SettingsView.size, content: SettingsView(model: model, updates: Snapshots.NoUpdates(), playWelcome: {}, pane: .speakers))
        window.orderFront(nil)
        defer { window.close() }
        let speakers = CGPoint(x: 63, y: 110), general = CGPoint(x: 63, y: 72), firstRow = CGPoint(x: 588, y: 282)
        try await wait { !scrollViews(in: window).isEmpty }

        click(firstRow, in: window)
        try await wait { showsPage(window) }
        let field = try #require(views(NSTextField.self, in: window).first)
        window.makeFirstResponder(field)
        try #require(field.currentEditor() as? NSTextView).insertText("Den", replacementRange: NSRange(location: 0, length: 0))
        try await wait { model.store.settings.looks.values.map(\.name) == ["Den"] }
        window.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53)!)
        try await wait { !showsPage(window) }

        click(firstRow, in: window)
        try await wait { showsPage(window) }
        click(general, in: window)
        try await wait { !showsPage(window) }

        click(speakers, in: window)
        try await Task.sleep(for: .milliseconds(500))
        try #require(!scrollViews(in: window).isEmpty)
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

    /// `point` is from the window's top left.
    private func click(_ point: CGPoint, in window: NSWindow) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let location = NSPoint(x: point.x, y: window.frame.height - point.y)
            window.sendEvent(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
        }
    }

    private func scrollViews(in window: NSWindow) -> [NSScrollView] {
        views(NSScrollView.self, in: window)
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
