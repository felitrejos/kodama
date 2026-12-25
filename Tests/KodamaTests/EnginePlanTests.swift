import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct EnginePlanTests {
    private let speakers = PreviewData.speakers
    private let klipsch = PreviewData.klipsch
    private let airPods = PreviewData.airPods
    private let display = PreviewData.display

    private func setups(
        sync: [AudioDevice]? = nil, lead: AudioDevice? = nil, destinations: Set<Destination> = [], defaultOutput: AudioDevice? = nil,
        levelled: Set<String> = []
    ) -> [Destination: EngineSetup] {
        EnginePlan.setups(
            sync: sync.map { ($0, lead?.uid) }, destinations: destinations,
            defaultOutputID: defaultOutput?.id, levelled: levelled, outputs: [speakers, klipsch, airPods, display])
    }

    @Test func syncCapturesEverythingOnTheLeadsClock() {
        let plan = setups(sync: [speakers, klipsch], lead: klipsch)
        #expect(plan == [.kodama: EngineSetup(outputs: [speakers.id, klipsch.id], capturesEverything: true, isSync: true, clockUID: klipsch.uid, bufferFrames: EnginePlan.wirelessBufferFrames)])
    }

    @Test func wiredSpeakersOrALoneSpeakerKeepTheUsualBuffer() {
        #expect(setups(sync: [speakers, display], lead: speakers)[.kodama]?.bufferFrames == nil)
        #expect(setups(sync: [klipsch], lead: klipsch)[.kodama]?.bufferFrames == nil)
    }

    @Test func withSyncOffAnAdjustedAppPlaysThroughTheMacsOutput() {
        let plan = setups(destinations: [.kodama], defaultOutput: klipsch)
        #expect(plan == [.kodama: EngineSetup(outputs: [klipsch.id], capturesEverything: false)])
    }

    @Test func nothingAdjustedRunsNoEngine() {
        #expect(setups(defaultOutput: klipsch).isEmpty)
    }

    @Test func aMacOutputKodamaDoesNotListRunsNoEngine() {
        let kodama = AudioDevice(id: 99, uid: "kodama", name: "Kodama", transport: .other, outputChannels: 2, inputChannels: 0)
        #expect(setups(destinations: [.kodama], defaultOutput: kodama).isEmpty)
    }

    @Test func anAppSentToASpeakerGetsAnEngineThereAlongsideSync() {
        let plan = setups(sync: [speakers, klipsch], lead: klipsch, destinations: [.device(uid: airPods.uid)])
        #expect(plan[.device(uid: airPods.uid)] == EngineSetup(outputs: [airPods.id], capturesEverything: false))
        #expect(plan[.kodama]?.isSync == true)
    }

    @Test func anAppSentToTheMacsOwnSpeakersDoesntWait() {
        let plan = setups(sync: [speakers, klipsch], lead: klipsch, destinations: [.device(uid: speakers.uid)])
        #expect(plan[.device(uid: speakers.uid)]?.bufferFrames == EnginePlan.instantBufferFrames)
    }

    @Test func withSyncOffAMacOutputAtKodamasLevelHasEverythingCaptured() {
        let plan = setups(defaultOutput: display, levelled: [display.uid])
        #expect(plan == [.kodama: EngineSetup(outputs: [display.id], capturesEverything: true)])
    }

    @Test func aSpeakerAtKodamasLevelThatIsNotPlayingRunsNoEngine() {
        #expect(setups(defaultOutput: klipsch, levelled: [display.uid]).isEmpty)
    }
}
