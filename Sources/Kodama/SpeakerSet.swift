import Foundation
import KodamaCore

/// The alignment results for one exact set of speakers playing together.
///
/// Results belong to the set, not the speaker: the aggregate pads each speaker to the
/// slowest one, so the same speaker measures differently next to different company.
struct SpeakerSet: Codable, Equatable {
    /// Device UIDs, which survive reconnects and reboots.
    var speakers: Set<String>
    var measurements: [String: Measurement] = [:]
    /// Automatic corrections per speaker, in seconds, which the next Align clears.
    var drifts: [String: Double] = [:]
    var calibratedAt: Date?
    /// The lead when the measurements were taken. Resampling adds a little delay to every
    /// speaker but the lead, so measurements only hold for the lead they were taken with.
    var measuredLeadUID: String?
    /// The lead when listening to the music lined the speakers up, without a measurement of
    /// each. Like measurements, it only holds for that lead.
    var listenedLeadUID: String?
    /// How each wireless speaker settles after it starts, by UID.
    var settling: [String: SettlingCurve] = [:]
    /// The lead when they were heard settling.
    var settlingLeadUID: String?

    init(speakers: Set<String>) {
        self.speakers = speakers
    }

    /// Whether there is anything worth keeping.
    var isAligned: Bool {
        !measurements.isEmpty || !drifts.isEmpty || listenedLeadUID != nil
    }

    /// Whether they were lined up, by a measurement of each or by listening, with this lead.
    func isAligned(ledBy lead: String) -> Bool {
        listenedLeadUID == lead || measuredLeadUID == lead && speakers.isSubset(of: measurements.keys)
    }

    private enum CodingKeys: String, CodingKey {
        case speakers, measurements, drifts, calibratedAt, measuredLeadUID, listenedLeadUID, settling, settlingLeadUID
    }

    /// Reads a set saved by any version of Kodama, including a group's from before sets, whose
    /// speakers were its `outputs`. Fields added later default instead of losing the rest.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        speakers = try container.decodeIfPresent(Set<String>.self, forKey: .speakers)
            ?? legacy.decodeIfPresent(Set<String>.self, forKey: .outputs) ?? []
        measurements = try container.decodeIfPresent([String: Measurement].self, forKey: .measurements) ?? [:]
        drifts = try container.decodeIfPresent([String: Double].self, forKey: .drifts) ?? [:]
        let trims = try legacy.decodeIfPresent([String: Double].self, forKey: .trims) ?? [:]
        drifts.merge(trims, uniquingKeysWith: +)
        calibratedAt = try container.decodeIfPresent(Date.self, forKey: .calibratedAt)
        // Alignments from before leads existed always had the built-in speakers as the clock.
        measuredLeadUID = try container.decodeIfPresent(String.self, forKey: .measuredLeadUID)
            ?? (measurements["BuiltInSpeakerDevice"] != nil ? "BuiltInSpeakerDevice" : nil)
        listenedLeadUID = try container.decodeIfPresent(String.self, forKey: .listenedLeadUID)
        settling = try container.decodeIfPresent([String: SettlingCurve].self, forKey: .settling) ?? [:]
        settlingLeadUID = try container.decodeIfPresent(String.self, forKey: .settlingLeadUID)
    }

    private enum LegacyKeys: String, CodingKey {
        case outputs, trims
    }
}
