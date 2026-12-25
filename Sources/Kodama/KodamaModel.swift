import AppKit
import CoreAudio
import Observation

/// Kodama as a whole: its parts, and what ties them together. The menu reads each part
/// directly; this carries changes from one part to the engines.
@MainActor
@Observable
final class KodamaModel {
    let store: SettingsStore
    let problems: Problems
    let devices: Devices
    let rooms: Rooms
    let mixer: Mixer
    let engines: Engines
    let alignment: Alignment
    let soundMenu: SoundMenuDriver
    let music: MusicSpeakers
    let nowPlaying: NowPlaying
    let beats: BeatListener

    /// Whether the menu is showing. While it's open Kodama follows every speaker's level.
    @ObservationIgnored private var isMenuOpen = false
    /// The speakers in the menu when it was last open or that dropped in since, by UID, for as
    /// long as they stay connected.
    @ObservationIgnored private var seen: Set<String>

    private init(store: SettingsStore, devices: Devices, apps: [AudioApp], kodamaOutputStatus: KodamaOutput.Status, music: MusicRemote, songs: SongRemote) {
        self.store = store
        self.devices = devices
        problems = Problems()
        rooms = Rooms(store: store, devices: devices, problems: problems)
        mixer = Mixer(store: store, devices: devices, apps: apps)
        engines = Engines(devices: devices, rooms: rooms, mixer: mixer, problems: problems)
        alignment = Alignment(store: store, rooms: rooms, mixer: mixer, engines: engines, problems: problems)
        soundMenu = SoundMenuDriver(store: store, rooms: rooms, problems: problems, status: kodamaOutputStatus)
        self.music = MusicSpeakers(store: store, remote: music)
        nowPlaying = NowPlaying(mixer: mixer, music: self.music, remote: songs)
        beats = BeatListener(devices: devices, rooms: rooms, mixer: mixer, music: self.music, nowPlaying: nowPlaying, engines: engines)
        seen = Set(devices.listedOutputs.map(\.uid))
    }

    /// Kodama on this Mac's audio, with the settings saved last time.
    convenience init() {
        let store = SettingsStore(defaults: .standard)
        self.init(store: store, devices: Devices(store: store), apps: [], kodamaOutputStatus: KodamaOutput.status, music: .live, songs: .live)
        startUp(soundRestarted: CommandLine.arguments.contains(KodamaOutput.soundRestartedArgument))
    }

    /// Fixed sample data for designing the menu without touching any audio.
    /// Kodama's own output is there while its status says the driver is installed.
    convenience init(previewOutputs: [AudioDevice], apps: [AudioApp], settings: KodamaSettings, defaultOutputID: AudioObjectID?, kodamaOutputStatus: KodamaOutput.Status = .unavailable, music: MusicRemote = .closed, songs: SongRemote = .silent) {
        self.init(previewOutputs: previewOutputs, apps: apps, store: SettingsStore(preview: settings), defaultOutputID: defaultOutputID, kodamaOutputStatus: kodamaOutputStatus, music: music, songs: songs)
    }

    /// Sample data sharing `store` with another model, as Kodama relaunched with other outputs
    /// connected.
    convenience init(previewOutputs: [AudioDevice], apps: [AudioApp], store: SettingsStore, defaultOutputID: AudioObjectID?, kodamaOutputStatus: KodamaOutput.Status = .unavailable, music: MusicRemote = .closed, songs: SongRemote = .silent) {
        let kodamaOutput = [.installed, .outdated].contains(kodamaOutputStatus) ? PreviewData.kodamaOutput : nil
        let devices = Devices(preview: previewOutputs, kodamaOutput: kodamaOutput, defaultOutputID: defaultOutputID, store: store)
        self.init(store: store, devices: devices, apps: apps, kodamaOutputStatus: kodamaOutputStatus, music: music, songs: songs)
    }

    private func startUp(soundRestarted: Bool) {
        rooms.startUp(soundRestarted: soundRestarted)
        let handle: (AudioChange) -> Void = { [weak self] in self?.handle($0) }
        devices.changed = handle
        rooms.changed = handle
        mixer.changed = handle
        engines.kodamaEngineStopping = { [weak alignment] in alignment?.cancelCalibration() }
        engines.reconciled = { [weak alignment] in alignment?.followSyncEngine() }
        engines.droppedOut = { [weak alignment] in alignment?.listenSoon() }
        engines.couldNotPlayTogether = { [weak rooms] in rooms?.holdToLead(because: $0) }
        devices.listen(
            devicesChanged: { [weak self] in self?.devicesChanged() },
            outputLevelChanged: { [weak rooms] in rooms?.followOutputLevel() })
        refreshHardwareLevels()
        mixer.listenForProcessChanges()
        mixer.refresh()
        _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if self?.soundMenu.isInstalling == false {
                    self?.rooms.rememberSetup()
                }
                self?.rooms.leaveKodamaOutput()
                self?.store.saveNow()
            }
        }
        engines.reconcile()
        rooms.rememberBalance()
    }

    func setMenuOpen(_ open: Bool) {
        guard open != isMenuOpen else {
            return
        }
        isMenuOpen = open
        if open {
            mixer.refreshPlayback()
        }
        devices.setWatchesEveryLevel(open)
        music.setWatches(open)
        let dances = open && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        nowPlaying.setWatches(dances)
        beats.setListens(dances)
        if open {
            refreshHardwareLevels()
            engines.checkForDropouts()
        } else {
            seen = Set(devices.listedOutputs.map(\.uid))
        }
    }

    /// Whether a speaker connected since you last saw it in the menu.
    func isNew(_ output: AudioDevice) -> Bool {
        !seen.contains(output.uid)
    }

    func see(_ output: AudioDevice) {
        seen.insert(output.uid)
    }

    /// One that leaves is new again when it's back.
    func forgetDeparted() {
        seen.formIntersection(devices.listedOutputs.map(\.uid))
    }

    /// Plays through one speaker alone, Apple Music included.
    func playOnly(_ output: AudioDevice) {
        rooms.playOnly(output)
        music.playOnlyOnMac()
    }

    private func handle(_ change: AudioChange) {
        switch change {
        case .engines: engines.reconcile()
        case .mix: engines.applyMix()
        }
    }

    // MARK: - Watching

    /// A speaker that reconnects gets a new object ID, which changes the needed setups, so
    /// the speakers playing together pick it up again with its saved volume and delay.
    private func devicesChanged() {
        let wasPlaying = rooms.outputsInSync == nil ? [] : rooms.playingSet
        if !soundMenu.isInstalling {
            rooms.outputsWillChange()
        }
        let (arrivals, move) = devices.refresh()
        if arrivals != nil {
            engines.recordDepartures(from: wasPlaying)
        }
        // Restarting Core Audio for the driver moves the Mac's output by itself, and brings
        // the speakers back one by one.
        if !soundMenu.isInstalling {
            if arrivals != nil {
                forgetDeparted()
                rooms.followSetup()
            }
            if let move {
                rooms.defaultOutputMoved(move)
            }
            if let arrivals {
                rooms.followOutputs(arrivals: arrivals)
            }
        }
        refreshHardwareLevels()
        engines.reconcile()
        rooms.rememberBalance()
    }

    private func refreshHardwareLevels() {
        // In case the listener missed a key press.
        rooms.followOutputLevel()
        devices.refreshHardwareLevels()
    }
}
