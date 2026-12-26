import Foundation
import Observation

/// The AirPlay speakers Apple Music can play to. Music sends to them itself, on macOS's shared
/// clock, so they need no aligning; Kodama only shows them and passes your choices on.
@MainActor
@Observable
final class MusicSpeakers {
    /// Whether macOS keeps Kodama from controlling Music.
    private(set) var isDenied = false
    /// The last speaker Music wouldn't add or take off, and which you asked for.
    private var refusal: (id: String, isSelected: Bool)?
    private var status: MusicRemote.Status?

    /// Changes Music hasn't made yet, in order.
    @ObservationIgnored private var waiting: [MusicRemote.Change] = []
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var isLooking = false
    /// Goes up with each change, so a look that began before one doesn't undo it.
    @ObservationIgnored private var changes = 0
    @ObservationIgnored private var volumesBeforeMute: [String: Int] = [:]
    private let store: SettingsStore
    private let remote: MusicRemote

    private static let lookInterval: Duration = .seconds(2)

    init(store: SettingsStore, remote: MusicRemote) {
        self.store = store
        self.remote = remote
    }

    /// The speakers to show, none while Music is closed or you haven't turned this on.
    var speakers: [MusicSpeaker] {
        isOn ? status?.speakers.filter(\.isAirPlay) ?? [] : []
    }

    /// Whether there are none to show because Music isn't open.
    var isWaitingForMusic: Bool {
        isOn && speakers.isEmpty && !remote.isRunning()
    }

    /// The speaker Music couldn't add or remove last.
    var stubborn: String? {
        refusal?.id
    }

    var isPlaying: Bool {
        status?.isPlaying == true
    }

    /// Whether you hear Music from the Mac's side too.
    var playsOnMac: Bool {
        isPlaying && mac?.isSelected == true
    }

    var isOn: Bool {
        store.settings.showsMusicSpeakers
    }

    /// Whether Music still has changes to make.
    var isSending: Bool {
        sending != nil
    }

    func setOn(_ isOn: Bool) {
        store.settings.showsMusicSpeakers = isOn
        isDenied = false
        if isOn {
            Task { await look() }
        } else {
            waiting = []
            status = nil
            refusal = nil
        }
    }

    /// Keeps up with Music while the menu shows its speakers. Music doesn't say when they change.
    func setWatches(_ watches: Bool) {
        watching?.cancel()
        watching = nil
        guard watches, isOn else {
            return
        }
        watching = Task { [weak self] in
            while !Task.isCancelled {
                await self?.look()
                try? await Task.sleep(for: Self.lookInterval)
            }
        }
    }

    /// Asks Music how things stand. Never opens Music.
    func look() async {
        guard isOn, remote.isRunning() else {
            status = nil
            return
        }
        guard sending == nil, !isLooking else {
            return
        }
        isLooking = true
        defer { isLooking = false }
        let changes = changes
        do {
            let current = try await remote.send(nil)
            if changes == self.changes {
                take(current)
            }
        } catch {
            fail(error)
        }
    }

    // MARK: - Actions

    /// Adds a speaker to those Music plays to, or takes it off. Music always keeps one, so
    /// the last one off hands Music back to the Mac.
    func toggle(_ speaker: MusicSpeaker) {
        guard let current = speakers.first(where: { $0.id == speaker.id }) else {
            return
        }
        if current.isSelected, let mac, selected == [current.id] {
            select(mac.id, true)
        }
        select(current.id, !current.isSelected)
    }

    /// Plays Music there and nowhere else.
    func playOnly(_ speaker: MusicSpeaker) {
        select(speaker.id, true)
        for other in selected where other != speaker.id {
            select(other, false)
        }
    }

    /// Plays Music on the Mac and nowhere else.
    func playOnlyOnMac() {
        if let mac {
            playOnly(mac)
        }
    }

    /// All the way down mutes it, at the volume a drag or swipe started from.
    func setVolume(_ volume: Int, for speaker: MusicSpeaker, gestureStart: Int) {
        let volume = min(max(volume, 0), 100)
        if volume == 0, gestureStart > 0 {
            volumesBeforeMute[speaker.id] = gestureStart
        }
        guard let index = index(of: speaker.id), status?.speakers[index].volume != volume else {
            return
        }
        status?.speakers[index].volume = volume
        waiting.removeAll { if case .volume(speaker.id, _) = $0 { true } else { false } }
        send(.volume(id: speaker.id, volume))
    }

    func changeVolume(of speaker: MusicSpeaker, by step: Double) {
        guard speaker.isSelected else {
            return
        }
        setVolume(speaker.volume + Int((step * 100).rounded()), for: speaker, gestureStart: speaker.volume)
    }

    /// Music has no mute for one speaker, so it's turned all the way down, and back to where
    /// it was.
    func toggleMute(_ speaker: MusicSpeaker) {
        setVolume(speaker.volume > 0 ? 0 : volumesBeforeMute[speaker.id] ?? 30, for: speaker, gestureStart: speaker.volume)
    }

    private var mac: MusicSpeaker? {
        status?.speakers.first { $0.kind == .computer }
    }

    private var selected: [String] {
        status?.speakers.filter(\.isSelected).map(\.id) ?? []
    }

    private func index(of id: String) -> Int? {
        status?.speakers.firstIndex { $0.id == id }
    }

    private func select(_ id: String, _ isSelected: Bool) {
        guard let index = index(of: id), status?.speakers[index].isSelected != isSelected else {
            return
        }
        status?.speakers[index].isSelected = isSelected
        send(.select(id: id, isSelected))
    }

    /// Passes changes on one at a time, and then shows what Music made of them.
    private func send(_ change: MusicRemote.Change) {
        changes += 1
        refusal = nil
        waiting.append(change)
        guard sending == nil else {
            return
        }
        sending = Task { [weak self] in
            await self?.sendWaiting()
        }
    }

    private func sendWaiting() async {
        var refused: [String: Bool] = [:]
        while !waiting.isEmpty {
            let change = waiting.removeFirst()
            var current: MusicRemote.Status?
            do {
                current = try await remote.send(change)
            } catch MusicRemote.Failure.closed {
                waiting = []
                refused = [:]
                fail(MusicRemote.Failure.closed)
                break
            } catch {
                fail(error)
            }
            if case .select(let id, let isSelected) = change {
                let isDone = current?.speakers.first { $0.id == id }?.isSelected == isSelected
                refused[id] = isDone ? nil : isSelected
            }
            if waiting.isEmpty, let current {
                take(current)
            }
        }
        sending = nil
        if isOn, let refused = refused.first {
            refusal = (refused.key, refused.value)
            await look()
        }
    }

    private func fail(_ error: any Error) {
        guard isOn else {
            return
        }
        let failure = error as? MusicRemote.Failure
        isDenied = failure == .denied
        if failure == .closed {
            status = nil
        }
    }

    private func take(_ current: MusicRemote.Status) {
        guard isOn else {
            return
        }
        isDenied = false
        if let refusal, current.speakers.first(where: { $0.id == refusal.id })?.isSelected == refusal.isSelected {
            self.refusal = nil
        }
        if current != status {
            status = current
        }
    }
}
