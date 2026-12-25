import AVFoundation
import Foundation
import KodamaCore
import Observation

/// Lines speakers playing together up by ear: Align plays a chirp through each one, while a
/// check listens to the music, often until the speakers are heard in step and now and then
/// after that.
@MainActor
@Observable
final class Alignment {
    struct CalibrationProgress: Equatable {
        /// The speaker being timed, once it starts.
        var output: AudioDevice?
        var fraction: Double
    }

    struct SyncChecked {
        let speakers: Set<String>
        let date: Date
        /// How much later each speaker had to play, by UID.
        let corrections: [String: Double]
    }

    private(set) var calibration: CalibrationProgress?
    /// When the sync check last heard a set of speakers in step, or put it back in step.
    private(set) var lastSyncCheck: SyncChecked?

    @ObservationIgnored private var calibrationTask: Task<Void, Never>?
    @ObservationIgnored private var syncCheckTask: Task<Void, Never>?
    /// The engine whose speakers it follows. Another one starts them over.
    @ObservationIgnored private weak var followedEngine: UnisonEngine?
    /// What it has heard since that engine started.
    private var follower: SyncFollower<String>?
    /// The one to listen to music with, if there is one.
    private var microphone: AudioDevice?
    @ObservationIgnored private var isListening = false
    @ObservationIgnored private var engineStarted = ContinuousClock.now
    @ObservationIgnored private var settlingTask: Task<Void, Never>?
    private let store: SettingsStore
    private let rooms: Rooms
    private let mixer: Mixer
    private let engines: Engines
    private let problems: Problems

    init(store: SettingsStore, rooms: Rooms, mixer: Mixer, engines: Engines, problems: Problems) {
        self.store = store
        self.rooms = rooms
        self.mixer = mixer
        self.engines = engines
        self.problems = problems
    }

    var isCalibrating: Bool {
        calibration != nil
    }

    /// Aligning lines speakers up against each other, so it takes two playing in sync.
    var canCalibrate: Bool {
        (rooms.outputsInSync?.count ?? 0) > 1
    }

    func calibrate() {
        guard canCalibrate, !isCalibrating else {
            return
        }
        problems.clear()
        calibrationTask = Task { await runCalibration() }
    }

    func cancelCalibration() {
        calibrationTask?.cancel()
    }

    /// What the Align button does: starts aligning, or stops it while it runs.
    func calibrateOrCancel() {
        isCalibrating ? cancelCalibration() : calibrate()
    }

    /// Whether the menu shows the Align button.
    var isOffered: Bool {
        canCalibrate || isCalibrating
    }

    // MARK: - Sync check

    /// How lined up the speakers playing together are.
    var status: SyncFollower<String>.Status {
        let isAligned = !rooms.needsCalibration
        return follower?.status(isAligned: isAligned, canListen: canCheckSync) ?? (isAligned ? .aligned : .unaligned)
    }

    /// Whether listening gave up because the microphone can't hear one of the speakers.
    var isOutOfEarshot: Bool {
        follower?.isOutOfEarshot == true
    }

    /// Whether a check can run now: speakers the microphone can hear playing together, with
    /// music to listen to.
    private var canCheckSync: Bool {
        store.settings.listensForSync && canCalibrate && !isCalibrating
            && rooms.canAllBeHeard && microphone != nil
            && mixer.apps.contains(where: \.isPlaying)
            && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// Runs the sync check now and then while Kodama's engine runs, and stops with it.
    func followSyncEngine() {
        guard let engine = engines.syncEngine else {
            syncCheckTask?.cancel()
            syncCheckTask = nil
            settlingTask?.cancel()
            follower = nil
            return
        }
        guard syncCheckTask == nil || followedEngine !== engine else {
            return
        }
        followedEngine = engine
        follow(engine.outputs)
    }

    /// Starts listening to speakers that just started playing together.
    func follow(_ outputs: [AudioDevice]) {
        rooms.stopFollowing()
        engineStarted = .now
        follower = newFollower(of: outputs, curves: rooms.settlingCurves)
        makeUpForSettling()
        listenNowAndThen()
    }

    private func newFollower(of outputs: [AudioDevice], curves: [String: SettlingCurve] = [:], isFromStart: Bool = true) -> SyncFollower<String> {
        let wireless = Set(outputs.filter(\.isWireless).map(\.uid))
        return SyncFollower(wireless: wireless, wired: Set(outputs.map(\.uid)).subtracting(wireless), curves: curves, isFromStart: isFromStart)
    }

    /// Seconds since the speakers started playing together.
    private func age(at moment: ContinuousClock.Instant = .now) -> Double {
        (moment - engineStarted) / .seconds(1)
    }

    /// Moves wireless speakers along as they settle, the way they did last time.
    private func makeUpForSettling() {
        settlingTask?.cancel()
        settlingTask = Task { [weak self] in
            while !Task.isCancelled, let self {
                // A listen needs the delays to hold still.
                if !isListening {
                    let leads = follower?.leads(at: age()) ?? [:]
                    rooms.makeUp(for: leads)
                    if leads.isEmpty {
                        return
                    }
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    /// A speaker cut out or changed how it's connected, so it may not be where it was. A
    /// listen that's still running heard it from before that, so it doesn't count.
    func listenSoon() {
        guard follower != nil else {
            return
        }
        follower?.disturb()
        rooms.stopMakingUp()
        listenNowAndThen()
    }

    /// Using a Bluetooth speaker's own microphone would drop its sound to call quality.
    private func findMicrophone() {
        microphone = AudioDevice.calibrationMicrophone().flatMap { $0.transport == .bluetooth ? nil : $0 }
    }

    private func listenNowAndThen() {
        findMicrophone()
        syncCheckTask?.cancel()
        syncCheckTask = Task { [weak self] in
            while !Task.isCancelled, let wait = self?.follower?.wait {
                try? await Task.sleep(for: wait)
                guard let self, !Task.isCancelled else {
                    return
                }
                findMicrophone()
                if canCheckSync, !isOutOfEarshot, follower?.unknown.isEmpty == false {
                    isListening = true
                    await checkSync()
                    isListening = false
                }
            }
        }
    }

    private func checkSync() async {
        guard let engine = engines.syncEngine, let microphone else {
            return
        }
        let delays = rooms.delays
        let heard = await arrivals(from: engine, with: microphone, delays: delays)
        guard !Task.isCancelled, engines.syncEngine === engine, rooms.delays == delays, rooms.canAllBeHeard else {
            return
        }
        let points = heard.map { heard in
            heard.reduce(into: [:]) { $0[$1.key] = SettlingCurve.Point(time: age(at: $1.value.heardAt), latency: $1.value.time - delays[$1.key, default: 0]) }
        }
        guard let step = follower?.heard(points, delays: delays, at: age()) else {
            return
        }
        SyncChecker.log.notice("\(self.describe(step, engine.outputs), privacy: .public), \(Int(self.age()), privacy: .public) s after they started")
        apply(step)
    }

    /// When each speaker it still has to listen to is heard, or nil if there was no telling.
    private func arrivals(from engine: UnisonEngine, with microphone: AudioDevice, delays: [String: Double]) async -> [String: SyncChecker.Arrival]? {
        let unknown = follower?.unknown ?? []
        let checker = SyncChecker(
            engine: engine, microphone: microphone, slowestLatency: rooms.slowestLatency, delays: delays,
            fade: { [weak self] in self?.engines.fade($0) },
            expected: { [weak self] output in
                guard let self else {
                    return nil
                }
                return follower?.expected(output.uid, at: age())
            })
        // The wireless ones first, since they're the ones on the move.
        return try? await checker.arrivals(of: engine.outputs.filter { unknown.contains($0.uid) }.sorted { $0.isWireless && !$1.isWireless })
    }

    /// Moves the speakers as a listen asks, or saves where they are.
    func apply(_ step: SyncFollower<String>.Step) {
        switch step {
        case .keep(let settling):
            if let settling {
                rooms.keepInStep(settling: settling)
            }
            lastSyncCheck = SyncChecked(speakers: rooms.playingSet, date: .now, corrections: [:])
        case .move(let corrections, let isUnlikeLastTime):
            if isUnlikeLastTime {
                rooms.stopMakingUp()
            }
            rooms.follow(corrections)
            lastSyncCheck = SyncChecked(speakers: rooms.playingSet, date: .now, corrections: corrections)
        case .wait:
            break
        }
    }

    private func describe(_ step: SyncFollower<String>.Step, _ outputs: [AudioDevice]) -> String {
        switch step {
        case .keep: "In step"
        case .wait: isOutOfEarshot ? "Can't hear one of them, giving up" : "Not sure, listening again in \(follower?.wait ?? .zero)"
        case .move(let corrections, _): "Moving " + outputs.map { "\($0.transport) \(Int((corrections[$0.uid, default: 0] * 1000).rounded())) ms" }.joined(separator: ", ")
        }
    }

    // MARK: - Align

    private func runCalibration() async {
        guard await MicrophoneRecorder.isAllowed() else {
            problems.show("Kodama needs the microphone to align your speakers.", about: .align, fix: .openMicrophoneSettings)
            return
        }
        guard let microphone = AudioDevice.calibrationMicrophone() else {
            problems.show("There is no microphone to align with.", about: .align)
            return
        }
        guard let engine = engines.syncEngine else {
            return
        }

        let speakers = rooms.playingSet
        let calibrator = Calibrator(engine: engine, microphone: microphone)
        calibration = CalibrationProgress(fraction: 0)
        defer { calibration = nil }
        do {
            let outcome = try await calibrator.measure { [weak self] output, fraction in
                self?.calibration = CalibrationProgress(output: output, fraction: fraction)
            }
            guard rooms.playingSet == speakers else {
                return
            }
            rooms.recordCalibration(outcome, leadUID: engine.clockDevice.uid)
            // The chirps may have caught a speaker that's still settling.
            follower = newFollower(of: engine.outputs, isFromStart: false)
            rooms.makeUp(for: [:])
            listenNowAndThen()
            if let problem = calibrationProblem(outcome, outputs: engine.outputs) {
                problems.show(problem, about: .align)
            } else {
                problems.clear()
            }
        } catch is CancellationError {
            // Stopped or rebuilt on purpose; nothing to report.
        } catch {
            problems.show(error.localizedDescription, about: .align)
        }
    }

    private func calibrationProblem(_ outcome: CalibrationOutcome, outputs: [AudioDevice]) -> String? {
        let names = { (uids: [String]) in outputs.filter { uids.contains($0.uid) }.map(self.store.settings.name(of:)).formatted(.list(type: .and)) }
        if !outcome.unsteady.isEmpty {
            return "\(names(outcome.unsteady)) gave a different answer each time, so it stays roughly in step for now. Move it or the Mac a little closer and align again."
        }
        if !outcome.unheard.isEmpty {
            return "Couldn't hear \(names(outcome.unheard)). Turn it up or move it closer, then try again."
        }
        return nil
    }
}
