import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DevicesTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch

    @Test func aHiddenSpeakerLeavesTheListUntilShown() {
        let model = PreviewData.model()
        model.devices.hide(klipsch)
        #expect(model.devices.listedOutputs == [speakers, PreviewData.airPods, PreviewData.airPodsMax])
        #expect(model.devices.hiddenOutputs == [klipsch, PreviewData.display])
        model.devices.show(klipsch)
        #expect(model.devices.hiddenOutputs == [PreviewData.display])
    }

    @Test func aSpeakerIsNewUntilItHasDroppedIn() {
        let model = KodamaModel(previewOutputs: [speakers, klipsch], apps: [], settings: KodamaSettings(), defaultOutputID: speakers.id)
        #expect(!model.isNew(speakers) && !model.isNew(klipsch), "There from the start")
        model.devices.hide(klipsch)
        model.setMenuOpen(true)
        model.setMenuOpen(false)
        model.devices.show(klipsch)
        model.setMenuOpen(true)
        #expect(model.isNew(klipsch) && !model.isNew(speakers))
        model.see(klipsch)
        #expect(!model.isNew(klipsch), "Not again when you come back from Apps")
        model.setMenuOpen(false)
    }

    @Test func aSpeakerThatLeftIsNewWhenItIsBack() {
        let model = KodamaModel(previewOutputs: [speakers, klipsch], apps: [], settings: KodamaSettings(), defaultOutputID: speakers.id)
        model.devices.hide(klipsch)
        model.forgetDeparted()
        model.devices.show(klipsch)
        #expect(model.isNew(klipsch) && !model.isNew(speakers))
    }

    @Test func aMoveAwayFromAnOutputThatLeftIsADeparture() {
        let move = OutputMove(from: klipsch.id, to: speakers, connected: [speakers.id], connectedAt: nil)
        #expect(move.departed)
        #expect(!move.arrived)
        #expect(!OutputMove(from: klipsch.id, to: speakers, connected: [speakers.id, klipsch.id], connectedAt: nil).departed)
    }

    @Test func aMoveToAnOutputThatJustConnectedIsAnArrival() {
        let now = ContinuousClock.now
        #expect(OutputMove(from: speakers.id, to: klipsch, connected: [speakers.id, klipsch.id], connectedAt: now - .seconds(3), now: now).arrived)
        #expect(!OutputMove(from: speakers.id, to: klipsch, connected: [speakers.id, klipsch.id], connectedAt: now - .seconds(60), now: now).arrived)
    }

    @Test func hidingASpeakerDropsKodamasVolumeForIt() {
        let model = PreviewData.model()
        let display = PreviewData.display
        model.rooms.show(display)
        model.devices.writeVolume(0.4, to: display)
        model.devices.writeMute(true, to: display)
        model.devices.hide(display)
        #expect(model.devices.kodamaGains.isEmpty)
    }

    @Test func kodamasMuteLeavesASpeakersOwnVolumeAlone() {
        let dac = AudioDevice(id: 6, uid: "dac", name: "USB DAC", transport: .usb, outputChannels: 2, inputChannels: 0, hasOwnMute: false)
        let model = KodamaModel(previewOutputs: [dac], apps: [], settings: KodamaSettings(), defaultOutputID: dac.id)
        model.devices.writeMute(true, to: dac)
        #expect(model.devices.kodamaGains == [dac.uid: 0])
        model.devices.writeMute(false, to: dac)
        #expect(model.devices.kodamaGains == [dac.uid: 1])
        #expect(model.devices.volume(of: dac) == 0.6)
    }

    @Test func aSpeakerBackAtFullVolumeIsHandedBackToMacOS() async throws {
        let model = PreviewData.model()
        let display = PreviewData.display
        model.rooms.show(display)
        model.devices.writeVolume(0.4, to: display)
        var changes: [AudioChange] = []
        model.devices.changed = { changes.append($0) }
        model.devices.writeVolume(1, to: display)
        #expect(changes == [.mix])
        let deadline = ContinuousClock.now + .seconds(10)
        while !model.devices.kodamaGains.isEmpty, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(model.devices.kodamaGains.isEmpty)
        #expect(changes == [.mix, .engines])
    }

    @Test func headphonesAreToldFromSpeakers() {
        func output(_ name: String, _ transport: AudioDevice.Transport, isWiredHeadphones: Bool = false) -> AudioDevice {
            AudioDevice(id: 9, uid: "output", name: name, transport: transport, outputChannels: 2, inputChannels: 0, isWiredHeadphones: isWiredHeadphones)
        }
        #expect(output("External Headphones", .builtIn, isWiredHeadphones: true).isWorn)
        #expect(output("Sam's AirPods Pro", .bluetooth).isWorn)
        #expect(!output("USB Speakers", .usb).isWorn)
    }

    @Test func aMutedOrWornSpeakerIsNotListenedTo() {
        let model = PreviewData.model()
        #expect(model.rooms.canAllBeHeard)
        model.rooms.toggleMute(speakers)
        #expect(!model.rooms.canAllBeHeard)
        model.rooms.toggleMute(speakers)
        model.rooms.toggle(PreviewData.airPods)
        #expect(!model.rooms.canAllBeHeard)
    }

    @Test func tickedSpeakersAreFollowedWithThePanelClosed() {
        let model = PreviewData.model(ticks: ["speakers", "klipsch"], kodamaOutputStatus: .installed)
        #expect(model.devices.followedOutputs.isSuperset(of: [speakers.id, klipsch.id]))
        #expect(!model.devices.followedOutputs.contains(PreviewData.airPods.id))
    }
}
