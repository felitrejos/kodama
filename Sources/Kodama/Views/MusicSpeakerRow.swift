import SwiftUI

/// The volume Apple Music plays at on one of its AirPlay speakers, or why it can't.
struct MusicSpeakerRow: View {
    let model: KodamaModel
    let speaker: MusicSpeaker
    @Binding var highlight: String?

    static func id(_ speaker: MusicSpeaker) -> String {
        "music \(speaker.id)"
    }

    var body: some View {
        let music = model.music
        HStack(spacing: 8) {
            SpeakerSymbol(symbol: speaker.symbolName, isActive: false)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.store.settings.name(of: speaker.id, onMac: speaker.name))
                    .fontWeight(.medium)
                    .truncationMode(.middle)
                if music.stubborn == speaker.id {
                    Text("Music couldn't change it")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if speaker.isSelected {
                CapsuleSlider(
                    value: Double(speaker.volume) / 100,
                    isMuted: speaker.volume == 0,
                    showsGlyph: true,
                    isAirPlay: true,
                    onToggleMute: { music.toggleMute(speaker) },
                    onChange: { value, start in music.setVolume(Int((value * 100).rounded()), for: speaker, gestureStart: Int((start * 100).rounded())) })
                    .frame(width: Design.sliderWidth)
            }
        }
        .panelRow(Self.id(speaker), highlight: $highlight)
        .help("Plays Apple Music over AirPlay")
        .musicSpeakerActions(music: music, speaker: speaker)
        .accessibilityHidden(true)
    }
}

/// The spirit of an AirPlay speaker, awake while Apple Music plays there. Music keeps those in
/// step itself, so they always dance together.
struct MusicSpirit: View {
    let model: KodamaModel
    let speaker: MusicSpeaker
    /// Which one in the row it is.
    let place: Int
    let unit: CGFloat
    /// How far the top of the clearing is above its foot.
    let ceiling: CGFloat
    let target: CGPoint?
    @Binding var highlight: String?

    @State private var knocks = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let music = model.music
        Dancer(
            dance: model.beats.onAirPlay, shape: speaker.spirit, place: place, unit: unit, ceiling: ceiling,
            isMoving: speaker.isSelected && music.isPlaying && !reduceMotion, lag: 0, colors: model.nowPlaying.song?.colors ?? []
        ) { pose in
            LivingSpirit(
                shape: speaker.spirit, unit: unit, look: model.store.settings.look(of: speaker.id), isAwake: speaker.isSelected, target: target,
                knocks: knocks, spin: pose.turn, height: pose.hop)
        }
        .contentShape(.rect)
        .onHover { inside in
            if inside {
                highlight = MusicSpeakerRow.id(speaker)
            } else if highlight == MusicSpeakerRow.id(speaker) {
                highlight = nil
            }
        }
        .onTapGesture {
            withAnimation(Design.animation(reducingMotion: reduceMotion)) {
                NSEvent.modifierFlags.contains(.option) ? music.playOnly(speaker) : music.toggle(speaker)
            }
        }
        .musicSpeakerActions(music: music, speaker: speaker)
        .onChange(of: speaker.isSelected) { _, wakes in
            if wakes {
                knocks += 1
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(model.store.settings.name(of: speaker.id, onMac: speaker.name)), Apple Music")
        .accessibilityValue(speaker.isSelected ? (Double(speaker.volume) / 100).formatted(.percent) : "")
        .accessibilityHint(speaker.isSelected ? "Stops Apple Music there" : "Plays Apple Music there too")
        .accessibilityAddTraits(speaker.isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { music.toggle(speaker) }
        .accessibilityAdjustableAction { direction in
            music.changeVolume(of: speaker, by: direction == .increment ? Design.volumeStep : -Design.volumeStep)
        }
    }
}

private extension View {
    func musicSpeakerActions(music: MusicSpeakers, speaker: MusicSpeaker) -> some View {
        contextMenu {
            Button("Play Music Only Here", systemImage: "speaker.wave.2") { music.playOnly(speaker) }
        }
    }
}
