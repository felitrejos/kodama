import AppKit
import CoreAudio
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct VisitsTests {
    @Test func onlyASpeakerThatWasReallyGoneIsGreeted() {
        let start = ContinuousClock.now
        var returns = Returns(here: ["speakers", "klipsch"])
        #expect(returns.follow(["speakers", "klipsch", "airpods"], at: start) == ["airpods"], "It was never here before")
        #expect(returns.follow(["speakers"], at: start + .seconds(5)).isEmpty)
        #expect(returns.follow(["speakers", "klipsch"], at: start + .seconds(20)).isEmpty, "Its link only blinked")
        #expect(returns.follow(["speakers", "klipsch", "airpods"], at: start + .seconds(70)) == ["airpods"])
    }

    @Test func whatReconnectsAsTheMacWakesIsNoNews() {
        let start = ContinuousClock.now
        var returns = Returns(here: ["speakers"])
        returns.wake(at: start)
        #expect(returns.follow(["speakers", "klipsch"], at: start + .seconds(4)).isEmpty)
        #expect(returns.follow(["speakers", "klipsch", "airpods"], at: start + .seconds(60)) == ["airpods"])
    }

    @Test(arguments: SpiritShape.allCases) func aSpiritDropsOntoItsNameAndLeavesForTheMenuBar(shape: SpiritShape) {
        let peek = Peek(id: "klipsch", name: "Klipsch", shape: shape, menuBarHeight: 37, isStill: false)
        play(peek, 1.2)
        #expect(peek.step == .peeking)
        #expect((peek.ceiling - peek.spirit.height - shape.crownToEyes) * peek.unit > 37 + shape.eyeRadius * peek.unit, "Its eyes are out from under the menu bar")
        play(peek, 1.6)
        #expect(peek.step == .standing)
        #expect(peek.spirit.height == 0 && peek.spirit.roll == 0)
        #expect(peek.tag.value > 0.95, "Its name can be read")
        play(peek, 2.4)
        #expect(peek.step == .over && peek.flight == 1)
    }

    @Test func withReducedMotionItOnlyFades() {
        let peek = Peek(id: "klipsch", name: "Klipsch", shape: .tower, menuBarHeight: 37, isStill: true)
        play(peek, 1)
        #expect(peek.spirit.height == 0 && peek.tag.value > 0.95)
        play(peek, 2.5)
        #expect(peek.step == .over && peek.flight == nil && peek.tag.value < 0.05)
    }

    @Test func turningTheVolumeIsNoticedOnceAndKodamasOwnChangesArent() {
        let speakers = PreviewData.speakers
        var settings = KodamaSettings()
        settings.ticks = [speakers.uid]
        let model = KodamaModel(previewOutputs: [speakers], apps: [], settings: settings, defaultOutputID: speakers.id)
        var turns = 0
        model.rooms.volumeTurned = { turns += 1 }
        model.devices.note(volume: 0.5, muted: false, of: speakers.id)
        model.rooms.rememberBalance()
        model.rooms.followOutputLevel()
        #expect(turns == 0)
        model.devices.note(volume: 0.6, muted: false, of: speakers.id)
        model.rooms.followOutputLevel()
        model.rooms.followOutputLevel()
        #expect(turns == 1)
        #expect(model.rooms.levels.map(\.volume).map { ($0 * 10).rounded() } == [6])
        model.devices.note(volume: nil, muted: true, of: speakers.id)
        model.rooms.followOutputLevel()
        #expect(turns == 2 && model.rooms.levels.map(\.isMuted) == [true])
        model.rooms.setVolume(0.2, for: speakers)
        model.rooms.followOutputLevel()
        #expect(turns == 2, "Its own slider needs no answer")
    }

    @Test func aSpeakersFirstLevelIsNoTurnOfTheVolume() throws {
        let display = PreviewData.display, klipsch = PreviewData.klipsch
        let model = KodamaModel(previewOutputs: [display, klipsch], apps: [], settings: KodamaSettings(), defaultOutputID: display.id)
        var turns = 0
        model.rooms.volumeTurned = { turns += 1 }
        model.rooms.rememberBalance()
        model.devices.note(volume: 0.5, muted: false, of: display.id)
        model.rooms.followOutputLevel()
        #expect(turns == 0, "It was only read for the first time")
        try model.devices.makeDefault(klipsch)
        #expect(model.devices.defaultOutput == klipsch)
        model.devices.note(volume: 0.2, muted: false, of: klipsch.id)
        model.rooms.followOutputLevel()
        #expect(turns == 0, "Another speaker's level says nothing about the keys")
    }

    @Test func anInterruptedPeekIsLetGo() {
        weak var gone: Peek?
        do {
            let peek = Peek(id: "klipsch", name: "Klipsch", shape: .tower, menuBarHeight: 37, isStill: false)
            play(peek, 0.5)
            gone = peek
        }
        #expect(gone == nil)
    }

    /// Visits on the main screen, with these speakers there from the start.
    private func visits(_ outputs: [AudioDevice], here: Set<String> = [], settings: KodamaSettings = KodamaSettings(), iconInset: CGFloat = 360, landed: @escaping () -> Void = {}) throws -> (KodamaModel, Visits) {
        var settings = settings
        settings.ticks = Set(outputs.map(\.uid))
        let model = KodamaModel(previewOutputs: outputs, apps: [], settings: settings, defaultOutputID: outputs.first?.id)
        let screen = try #require(NSScreen.main).frame
        let visits = Visits(store: model.store, devices: model.devices, rooms: model.rooms, here: here) {
            Visits.Spot(screen: screen, menuBarHeight: 33, icon: NSRect(x: screen.maxX - iconInset, y: screen.maxY - 33, width: 24, height: 33))
        } landed: {
            landed()
        }
        return (model, visits)
    }

    private func play(_ visits: Visits, _ seconds: Double) {
        for _ in 0..<Int(seconds * 60) {
            visits.advance(by: 1 / 60)
        }
    }

    @Test func aSpeakerThatConnectsIsGreetedUnlessItComesAndGoesWithYourPicks() throws {
        let airPlay = AudioDevice(id: 31, uid: "airplay", name: "Bedroom", transport: .airPlay, outputChannels: 2, inputChannels: 0)
        var landings = 0
        let (_, visits) = try visits([airPlay, PreviewData.speakers, PreviewData.klipsch, PreviewData.airPods], here: ["speakers"]) { landings += 1 }
        visits.outputsChanged()
        #expect(visits.peek?.spirit.id == "klipsch")
        let window = try #require(visits.window)
        #expect(window.frame.maxY == NSScreen.main?.frame.maxY, "It hangs from the very top, behind the menu bar")
        #expect(window.ignoresMouseEvents)
        play(visits, 5.5)
        #expect(landings == 1 && visits.peek?.spirit.id == "airpods", "One after the other")
        visits.leave()
        visits.outputsChanged()
        #expect(visits.peek == nil && visits.window == nil, "Greeted once")
    }

    @Test func openingTheMenuForgetsWhoWasStillToCome() throws {
        let (_, visits) = try visits([PreviewData.klipsch, PreviewData.airPods])
        visits.outputsChanged()
        visits.leave()
        visits.outputsChanged()
        #expect(visits.peek == nil)
    }

    @Test(arguments: [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification])
    func nobodyIsGreetedAsTheMacWakes(notification: Notification.Name) throws {
        let (_, visits) = try visits([PreviewData.klipsch])
        NSWorkspace.shared.notificationCenter.post(name: notification, object: nil)
        visits.outputsChanged()
        #expect(visits.peek == nil)
    }

    @Test func aSpeakerThatConnectsMeanwhileWaitsForTheLevelsToLeave() throws {
        let (_, visits) = try visits([PreviewData.speakers, PreviewData.klipsch], here: ["speakers"], iconInset: 60)
        visits.volumeTurned()
        let window = try #require(visits.window), screen = try #require(NSScreen.main)
        #expect(window.frame.maxY == screen.frame.maxY && window.ignoresMouseEvents)
        #expect(window.frame.maxX - ChorusView.brim <= screen.frame.maxX - 320, "Clear of what macOS shows of the volume")
        visits.outputsChanged()
        #expect(visits.chorus != nil && visits.peek == nil)
        play(visits, 2.5)
        #expect(visits.chorus == nil && visits.peek?.spirit.id == "klipsch")
        visits.leave()
    }

    @Test(arguments: [10, 30, 120], [-1, 1])
    func aSliderPullsNoFurtherThanTheKeys(readings: Int, direction: Float) {
        func level(_ volume: Float) -> [Chorus.Level] {
            [Chorus.Level(speaker: PreviewData.speakers, volume: Double(volume), isMuted: false)]
        }
        let chorus = Chorus(level(0.5), menuBarHeight: 37, isStill: false)
        play(chorus, 1)
        let rest = chorus.singers[0].depth
        var pull = 0.0
        for reading in 1...readings / 2 {
            _ = chorus.take(level(0.5 + direction * 0.25 * Float(reading) / Float(readings / 2)))
            for _ in 0..<4 {
                chorus.advance(by: 1 / Double(readings) / 4)
                pull = max(pull, abs(chorus.singers[0].depth - rest))
            }
        }
        #expect(pull > 1 && pull < 10, "\(pull) pt")
    }

    /// Opening the panel reads the level again, in case a turn of the volume was missed.
    @Test func theSpiritsStayInAsThePanelOpens() throws {
        let model = KodamaModel(previewOutputs: [PreviewData.speakers], apps: [], settings: KodamaSettings(), defaultOutputID: PreviewData.speakers.id)
        model.rooms.rememberBalance()
        let menuBar = MenuBarController(model: model) {}
        var wasOpen: [Bool] = []
        model.rooms.volumeTurned = { wasOpen.append(menuBar.isOpen) }
        model.devices.note(volume: 0.9, muted: nil, of: PreviewData.speakers.id)
        let buttons = NSApp.windows.compactMap { $0.contentView?.firstButton(labeled: "Kodama") }
        let button = try #require(buttons.first)
        button.sendAction(button.action, to: button.target)
        #expect(wasOpen == [true])
        button.sendAction(button.action, to: button.target)
        #expect(!menuBar.isOpen)
    }

    @Test func onlySpeakersThatPlayShowTheirLevel() {
        let model = PreviewData.model(ticks: ["speakers", "klipsch"], kodamaOutputStatus: .installed)
        #expect(model.rooms.levels.count == 2)
        model.rooms.holdToLead(because: "These speakers couldn't start together.")
        #expect(model.rooms.levels.map(\.speaker) == [model.rooms.leadSpeaker])
    }

    @Test func spiritsStayInWhenYouSaySoOrSomethingElseIsOn() throws {
        var kept = KodamaSettings()
        kept.letsSpiritsOut = false
        for (settings, isTaken) in [(kept, false), (KodamaSettings(), true)] {
            let (_, visits) = try visits([PreviewData.speakers], settings: settings)
            visits.isTaken = { isTaken }
            visits.outputsChanged()
            visits.volumeTurned()
            #expect(visits.peek == nil && visits.chorus == nil)
        }
    }

    @Test(arguments: [1, 4, 12]) func turningTheVolumeAgainKeepsTheSpiritsOut(count: Int) throws {
        let outputs = (1...count).map { AudioDevice(id: AudioObjectID(40 + $0), uid: "\($0)", name: "Speaker \($0)", transport: .bluetooth, outputChannels: 2, inputChannels: 0) }
        let (_, visits) = try visits(outputs, here: Set(outputs.map(\.uid)))
        visits.volumeTurned()
        let chorus = visits.chorus
        #expect(chorus?.singers.isEmpty == false)
        visits.volumeTurned()
        #expect(visits.chorus === chorus)
        visits.leave()
    }

    @Test(arguments: [false, true]) func awakeSpiritsHangInUntilTheVolumeHasBeenStill(isStill: Bool) throws {
        let cast = [PreviewData.speakers, PreviewData.klipsch, PreviewData.airPods, PreviewData.display]
        func levels(_ volume: Double) -> [Chorus.Level] {
            cast.map { Chorus.Level(speaker: $0, volume: volume, isMuted: false) }
        }
        let chorus = Chorus(levels(0.5), menuBarHeight: 37, isStill: isStill)
        play(chorus, 1)
        #expect(chorus.take(levels(0.6)))
        play(chorus, 1.2)
        for singer in chorus.singers {
            #expect(singer.depth - (singer.spirit.shape.crownToEyes + singer.spirit.shape.eyeRadius) * singer.unit > 37, "Its eyes are out from under the menu bar")
            #expect(singer.depth + 62 < ChorusView.height, "Its level fits")
            #expect(abs(singer.volume.value - 0.6) < 0.01)
        }
        #expect(!chorus.take(Array(levels(0.6).dropLast())), "A speaker left: that's another group")
        play(chorus, 1)
        #expect(chorus.isOver)
        #expect(isStill || chorus.singers.allSatisfy { $0.depth < 10 }, "Back up out of sight")
        #expect(!chorus.take(levels(0.7)))
    }

    private func play(_ chorus: Chorus, _ seconds: Double) {
        for _ in 0..<Int(seconds * 60) {
            chorus.advance(by: 1 / 60)
        }
    }

    private func play(_ peek: Peek, _ seconds: Double) {
        for _ in 0..<Int(seconds * 60) {
            peek.advance(by: 1 / 60)
        }
    }
}

private extension NSView {
    func firstButton(labeled label: String) -> NSStatusBarButton? {
        if let button = self as? NSStatusBarButton, button.accessibilityLabel() == label {
            return button
        }
        return subviews.compactMap { $0.firstButton(labeled: label) }.first
    }
}
