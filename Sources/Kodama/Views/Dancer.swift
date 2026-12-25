import KodamaCore
import SwiftUI

/// A spirit dancing while music plays, with notes rising from its head to a song. All of it comes
/// from the clock, so every spirit playing dances in step with the others, or `lag` beats behind.
struct Dancer<Content: View>: View {
    let dance: Dance
    let shape: SpiritShape
    /// Which one in the row it is, so neighbours don't send up the same notes.
    let place: Int
    let unit: CGFloat
    /// How far the notes can rise from its foot.
    let ceiling: CGFloat
    let isMoving: Bool
    /// How many beats behind it dances, as the speaker it stands for plays until they're aligned.
    let lag: Double
    let colors: [AlbumColor]
    @ViewBuilder let content: (Groove.Pose) -> Content

    @State private var performer = Performer()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !isMoving)) { context in
            dancing(isMoving ? performer.dance(to: dance, at: context.date, lag: lag, place: place, colors: colors) : performer.rest())
        }
    }

    private func dancing(_ pose: Groove.Pose) -> some View {
        content(pose)
            .scaleEffect(x: 1 + 0.08 * pose.dip, y: 1 - 0.12 * pose.dip, anchor: .bottom)
            .rotationEffect(.degrees(pose.sway), anchor: .bottom)
            .offset(x: pose.shift * unit, y: -pose.hop * unit)
            .animation(isMoving ? nil : .spring(duration: 0.6), value: isMoving)
            .overlay(alignment: .bottom) {
                ZStack {
                    if isMoving {
                        notes
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.4), value: isMoving)
            }
    }

    private var notes: some View {
        let from = shape.height * unit
        return ZStack {
            ForEach(performer.notes) { note in
                Image(systemName: note.symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(color(of: note))
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    .scaleEffect(note.scale)
                    .rotationEffect(.degrees(note.tilt))
                    .opacity(note.opacity)
                    .offset(x: note.drift * unit, y: -from - note.rise * max(ceiling - from, 2 * unit))
            }
        }
        .allowsHitTesting(false)
    }

    private func color(of note: MusicNote) -> Color {
        note.color.map { Color(hue: $0.hue, saturation: $0.saturation, brightness: $0.brightness) } ?? Color(hue: 0.11, saturation: 0.12, brightness: 1)
    }
}

/// A note on its way from a spirit's head to the sky.
struct MusicNote: Identifiable, Equatable {
    /// The beat of the dance it left on.
    let id: Int
    /// Which of its spirit's notes it is, counted from a different one for each spirit.
    let count: Int
    /// The one it left with, if the song's cover has any.
    let color: AlbumColor?
    let left: Date
    /// How far it has come, 0 to 1.
    private(set) var rise = 0.0

    private static let life = 2.4

    /// The same note at `time`, unless it's gone by then.
    func risen(at time: Date) -> MusicNote? {
        var note = self
        note.rise = time.timeIntervalSince(left) / Self.life
        return note.rise < 1 ? note : nil
    }

    var symbol: String {
        count % 5 < 2 ? "music.quarternote.3" : "music.note"
    }

    /// To one side and then the other, in the spirits' units.
    var drift: Double {
        let side = count.isMultiple(of: 2) ? 1.0 : -1
        return side * (0.5 + 0.5 * rise + 0.3 * sin(rise * 2.5 * .pi))
    }

    var tilt: Double {
        12 * sin(rise * 3 * .pi + Double(count))
    }

    /// Pops out of the head.
    var scale: Double {
        let part = min(rise / 0.12, 1)
        return 0.3 + 0.7 * part * (1 + 0.4 * sin(part * .pi))
    }

    var opacity: Double {
        min(rise / 0.06, 1) * min((1 - rise) / 0.35, 1)
    }
}
