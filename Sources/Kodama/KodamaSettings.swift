import Foundation

/// What Kodama remembers between launches, keyed by device UID and bundle ID so it survives
/// reconnects and relaunches.
struct KodamaSettings: Codable, Equatable {
    /// The speakers you ticked: one plays like any Mac output, two or more play in sync.
    /// Launch fills it when empty: with the Mac's output, the speakers you last played
    /// together, or the built-in speakers.
    var ticks: Set<String> = []
    /// The last speakers you played together, which picking Kodama in the Sound menu brings back.
    var lastTogether: Set<String> = []
    /// The names of the speakers in `ticks`, `lastTogether`, `setups` and `appRoutes`, for
    /// listing those that aren't connected.
    var speakerNames: [String: String] = [:]
    /// Who plays in each setup Kodama has seen, the one used last at the end.
    var setups: [Setup] = []
    /// The speakers connected when Kodama last looked, to tell a launch somewhere else.
    var lastConnected: Set<String> = []
    /// Whether Kodama listens to the music now and then to keep speakers in step.
    var listensForSync = true
    /// Whether Apple Music's AirPlay speakers are listed.
    var showsMusicSpeakers = false
    /// Whether the rope on the menu bar icon is red.
    var showsRope = false
    /// Whether spirits come out onto the desktop, as when their speaker connects.
    var letsSpiritsOut = true
    /// Whether macOS has let Kodama hear what apps play.
    var hearsApps = false
    /// Whether the opening has played.
    var hasSeenOpening = false
    /// Alignment results, one for each set of speakers you aligned.
    var alignments: [SpeakerSet] = []
    /// Speakers you hid from the menu.
    var hiddenOutputs: Set<String> = []

    /// How you dressed each speaker's spirit, by the speaker's UID or its ID in Apple Music.
    var looks: [String: Look] = [:]

    /// Per-app volume and mute, keyed by bundle ID. Muted apps keep their volume for later.
    var appVolumes: [String: Float] = [:]
    var mutedApps: Set<String> = []
    /// Apps sent to one speaker instead of wherever Kodama plays: bundle ID to device UID.
    var appRoutes: [String: String] = [:]
    /// Apps that play right away on the Mac's own speakers, by bundle ID.
    var instantApps: Set<String> = []
    /// Apps you hid from the menu. Kodama leaves them alone at full volume.
    var hiddenApps: Set<String> = []
    /// Kodama's own volume and mute for speakers that have none, like most monitors, keyed by
    /// device UID. A speaker is in `kodamaVolumes` while Kodama turns it up or down.
    var kodamaVolumes: [String: Float] = [:]
    var kodamaMutes: Set<String> = []

    /// The driver version you said Not Now to updating to.
    var skippedDriverVersion: String?

    private static let key = "settings"

    init() {}

    private enum CodingKeys: String, CodingKey {
        case ticks, lastTogether, speakerNames, alignments, hiddenOutputs
        case setups, lastConnected, listensForSync, showsMusicSpeakers, showsRope, letsSpiritsOut, hearsApps, hasSeenOpening, looks
        case appVolumes, mutedApps, appRoutes, instantApps, hiddenApps, skippedDriverVersion
        /// Named when Kodama was Kodo.
        case kodamaVolumes = "kodoVolumes", kodamaMutes = "kodoMutes"
    }

    /// Saves from before ticks, read once: named groups with a Speaker Sync switch, and
    /// before groups, one set of speakers whose alignment sat at the top level.
    private enum LegacyKeys: String, CodingKey {
        case groups, activeGroupID, syncEnabled, selectedOutputs
        /// 1.0.0 could turn setups off.
        case remembersSetups
    }

    private struct LegacyGroup: Decodable {
        var id: UUID?
        var outputs: Set<String>?
    }

    /// Fields added later are missing from older saves; default them instead of losing the rest.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        if let ticks = try container.decodeIfPresent(Set<String>.self, forKey: .ticks) {
            self.ticks = ticks
            lastTogether = try container.decodeIfPresent(Set<String>.self, forKey: .lastTogether) ?? []
            speakerNames = try container.decodeIfPresent([String: String].self, forKey: .speakerNames) ?? [:]
        } else {
            try carryOverSync(from: legacy)
        }
        if let alignments = try container.decodeIfPresent([SpeakerSet].self, forKey: .alignments) {
            self.alignments = alignments
        } else if let groups = try legacy.decodeIfPresent([SpeakerSet].self, forKey: .groups) {
            alignments = Self.carriedOver(groups)
        } else {
            var set = try SpeakerSet(from: decoder)
            set.speakers = try legacy.decodeIfPresent(Set<String>.self, forKey: .selectedOutputs) ?? []
            alignments = Self.carriedOver([set])
        }
        if try legacy.decodeIfPresent(Bool.self, forKey: .remembersSetups) != false {
            setups = try container.decodeIfPresent([Setup].self, forKey: .setups) ?? []
        }
        lastConnected = try container.decodeIfPresent(Set<String>.self, forKey: .lastConnected) ?? []
        listensForSync = try container.decodeIfPresent(Bool.self, forKey: .listensForSync) ?? true
        showsMusicSpeakers = try container.decodeIfPresent(Bool.self, forKey: .showsMusicSpeakers) ?? false
        showsRope = try container.decodeIfPresent(Bool.self, forKey: .showsRope) ?? false
        letsSpiritsOut = try container.decodeIfPresent(Bool.self, forKey: .letsSpiritsOut) ?? true
        hearsApps = try container.decodeIfPresent(Bool.self, forKey: .hearsApps) ?? false
        hasSeenOpening = try container.decodeIfPresent(Bool.self, forKey: .hasSeenOpening) ?? false
        hiddenOutputs = try container.decodeIfPresent(Set<String>.self, forKey: .hiddenOutputs) ?? []
        looks = try container.decodeIfPresent([String: Look].self, forKey: .looks) ?? [:]
        appVolumes = try container.decodeIfPresent([String: Float].self, forKey: .appVolumes) ?? [:]
        mutedApps = try container.decodeIfPresent(Set<String>.self, forKey: .mutedApps) ?? []
        // Saves from 0.4.0 and before kept an app turned all the way down at 0, which is mute
        // now, and could boost one past full volume, which Kodama no longer does.
        for (id, volume) in appVolumes where volume == 0 || volume > 1 {
            appVolumes[id] = nil
            if volume == 0 {
                mutedApps.insert(id)
            }
        }
        appRoutes = try container.decodeIfPresent([String: String].self, forKey: .appRoutes) ?? [:]
        instantApps = try container.decodeIfPresent(Set<String>.self, forKey: .instantApps) ?? []
        hiddenApps = try container.decodeIfPresent(Set<String>.self, forKey: .hiddenApps) ?? []
        kodamaVolumes = try container.decodeIfPresent([String: Float].self, forKey: .kodamaVolumes) ?? [:]
        kodamaMutes = try container.decodeIfPresent(Set<String>.self, forKey: .kodamaMutes) ?? []
        skippedDriverVersion = try container.decodeIfPresent(String.self, forKey: .skippedDriverVersion)
    }

    /// The group Sync played is ticked if Sync was on, and becomes the speakers you last played
    /// together if it had two or more.
    private mutating func carryOverSync(from legacy: KeyedDecodingContainer<LegacyKeys>) throws {
        let groups = try legacy.decodeIfPresent([LegacyGroup].self, forKey: .groups) ?? []
        let activeID = try legacy.decodeIfPresent(UUID.self, forKey: .activeGroupID)
        let selected = try legacy.decodeIfPresent(Set<String>.self, forKey: .selectedOutputs)
        let active = (groups.first { $0.id == activeID } ?? groups.first)?.outputs ?? selected ?? []
        if active.count > 1 {
            lastTogether = active
        }
        if try legacy.decodeIfPresent(Bool.self, forKey: .syncEnabled) == true {
            ticks = active
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ticks, forKey: .ticks)
        try container.encode(lastTogether, forKey: .lastTogether)
        try container.encode(speakerNames, forKey: .speakerNames)
        try container.encode(alignments, forKey: .alignments)
        try container.encode(setups, forKey: .setups)
        try container.encode(lastConnected, forKey: .lastConnected)
        try container.encode(listensForSync, forKey: .listensForSync)
        try container.encode(showsMusicSpeakers, forKey: .showsMusicSpeakers)
        try container.encode(showsRope, forKey: .showsRope)
        try container.encode(letsSpiritsOut, forKey: .letsSpiritsOut)
        try container.encode(hearsApps, forKey: .hearsApps)
        try container.encode(hasSeenOpening, forKey: .hasSeenOpening)
        try container.encode(hiddenOutputs, forKey: .hiddenOutputs)
        try container.encode(looks, forKey: .looks)
        try container.encode(appVolumes, forKey: .appVolumes)
        try container.encode(mutedApps, forKey: .mutedApps)
        try container.encode(appRoutes, forKey: .appRoutes)
        try container.encode(instantApps, forKey: .instantApps)
        try container.encode(hiddenApps, forKey: .hiddenApps)
        try container.encode(kodamaVolumes, forKey: .kodamaVolumes)
        try container.encode(kodamaMutes, forKey: .kodamaMutes)
        try container.encodeIfPresent(skippedDriverVersion, forKey: .skippedDriverVersion)
    }

    /// Alignments saved on groups, before they belonged to a set of speakers: those of two or
    /// more speakers with something measured, the newest where groups shared their speakers.
    private static func carriedOver(_ saved: [SpeakerSet]) -> [SpeakerSet] {
        let aligned = saved.filter { $0.speakers.count > 1 && $0.isAligned }
        let newestFirst = aligned.sorted { ($0.calibratedAt ?? .distantPast) > ($1.calibratedAt ?? .distantPast) }
        var seen: Set<Set<String>> = []
        return newestFirst.filter { seen.insert($0.speakers).inserted }
    }

    /// Saved measurements whose runs disagreed by more than this are dropped at launch.
    static let trustedSpread = 0.005

    /// Whether a volume is close enough to 100% that Kodama has nothing to do for it.
    static func isFullVolume(_ volume: Float) -> Bool {
        abs(volume - 1) < 0.005
    }

    /// Drops what shouldn't carry over into a new launch: alignments whose runs disagreed
    /// wildly, from before results had to agree, where the approximate alignment is safer;
    /// apps and speakers left at full volume and otherwise untouched, which Kodama shouldn't
    /// capture; and anything set for an app you hid, which Kodama leaves alone.
    mutating func tidyForLaunch() {
        for index in alignments.indices {
            alignments[index].measurements = alignments[index].measurements.filter { $0.value.spread <= Self.trustedSpread }
        }
        appVolumes = appVolumes.filter { id, volume in
            !hiddenApps.contains(id) && (!Self.isFullVolume(volume) || mutedApps.contains(id) || appRoutes[id] != nil)
        }
        mutedApps.subtract(hiddenApps)
        instantApps.subtract(hiddenApps)
        appRoutes = appRoutes.filter { !hiddenApps.contains($0.key) }
        kodamaVolumes = kodamaVolumes.filter { uid, volume in !Self.isFullVolume(volume) || kodamaMutes.contains(uid) }
    }

    static func isSaved(in defaults: UserDefaults) -> Bool {
        defaults.data(forKey: key) != nil
    }

    static func load(from defaults: UserDefaults) -> KodamaSettings {
        guard
            let data = defaults.data(forKey: key),
            let settings = try? JSONDecoder().decode(KodamaSettings.self, from: data)
        else {
            return KodamaSettings()
        }
        return settings
    }

    func save(to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(self) else {
            return
        }
        defaults.set(data, forKey: Self.key)
    }
}
