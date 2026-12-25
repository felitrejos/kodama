/// A speaker as Settings lists it: one that's connected, one Apple Music plays to by itself,
/// or one you used that isn't here.
struct KnownSpeaker: Identifiable {
    enum Place {
        case here(AudioDevice), music(MusicSpeaker), away
    }

    let id: String
    let name: String
    let macName: String
    let shape: SpiritShape
    let symbol: String
    let place: Place

    var output: AudioDevice? {
        if case .here(let output) = place { output } else { nil }
    }

    var isAway: Bool {
        if case .away = place { true } else { false }
    }
}

extension KodamaModel {
    var knownSpeakers: [KnownSpeaker] {
        let settings = store.settings
        return devices.outputs.map { output in
            KnownSpeaker(id: output.uid, name: settings.name(of: output), macName: output.name, shape: output.spirit, symbol: output.symbolName, place: .here(output))
        } + music.speakers.map { speaker in
            KnownSpeaker(
                id: speaker.id, name: settings.name(of: speaker.id, onMac: speaker.name), macName: speaker.name, shape: speaker.spirit,
                symbol: speaker.symbolName, place: .music(speaker))
        } + rooms.absentSpeakers.map { speaker in
            KnownSpeaker(
                id: speaker.uid, name: speaker.name, macName: speaker.macName, shape: SpiritShape(named: speaker.macName, uid: speaker.uid),
                symbol: AudioDevice.symbolName(named: speaker.macName), place: .away)
        }
    }

    /// What a speaker's spirit knocks through, and how loud: the speaker itself or, for one
    /// Kodama can't play on right now, the Mac, more softly.
    func knock(of speaker: KnownSpeaker) -> (output: AudioDevice, gain: Float)? {
        guard let output = speaker.output ?? devices.outputs.first(where: { $0.transport == .builtIn }) ?? devices.defaultOutput else {
            return nil
        }
        return (output, (devices.kodamaGains[output.uid] ?? 1) * (speaker.output == nil ? 0.5 : 1))
    }
}
