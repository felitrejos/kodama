import Foundation
import KodamaCore

/// How spirits move to what plays: from beat to beat, through a few steps that suit the song.
struct Groove: Equatable {
    /// To anything but a song: rocking gently, in a rhythm of its own.
    static let resting = Groove(period: 1.2, beat: start, song: nil)
    /// To a song whose beat can't be heard, as when it plays only on AirPlay speakers.
    static let free = Groove(period: 0.62, beat: start, song: Song(isLively: false, landing: 0))

    private static let start = Date(timeIntervalSinceReferenceDate: 0)
    /// Music with a faster beat than this is danced to on every other one.
    private static let fastest = 0.42

    struct Song: Equatable {
        var isLively: Bool
        /// How much of each beat shows, 0 to 1. Nobody should stamp where there's no beat.
        let landing: Double
        /// How energetic it is, 0 to 1.
        var energy = 0.0
    }

    /// Seconds from one beat to the next.
    let period: Double
    /// When one of them is heard.
    let beat: Date
    let song: Song?
    /// How many of the music's beats one of the dance's takes.
    private let pace: Double

    private init(period: Double, beat: Date, song: Song?, pace: Double = 1) {
        self.period = period
        self.beat = beat
        self.song = song
        self.pace = pace
    }

    static func following(period: Double, beat: Date, energy: Double) -> Groove {
        Groove(period: period, beat: beat, song: Song(isLively: energy > 0.4, landing: 1, energy: energy), pace: period < fastest ? 2 : 1)
    }

    /// How many beats it has danced.
    func beats(at time: Date) -> Double {
        time.timeIntervalSince(beat) / secondsPerBeat
    }

    var secondsPerBeat: Double {
        period * pace
    }

    /// The same groove counted on from `other` at `time`, so the dance goes on where it was.
    /// Which beat was heard last says nothing about where in the dance it falls, and a song that's
    /// hardly different is no reason to dance another way.
    func continuing(_ other: Groove, at time: Date) -> Groove {
        let pace = abs(period / other.period - 1) < 0.05 ? other.pace : pace
        var song = song
        if let energy = song?.energy, other.song?.isLively == true {
            song?.isLively = energy > 0.28
        }
        let same = Groove(period: period, beat: beat, song: song, pace: pace)
        let ahead = (same.beats(at: time) - other.beats(at: time)) * pace
        return Groove(period: period, beat: beat + ahead.rounded() * period, song: song, pace: pace)
    }

    /// How a spirit `lag` beats behind holds itself.
    func pose(at time: Date, lag: Double) -> Pose {
        let beats = beats(at: time) - lag
        guard let song else {
            return Pose(sway: 3 * cos(beats * .pi))
        }
        let steps = song.isLively ? Step.lively : Step.calm
        let turn = (beats / Step.length).rounded(.down)
        let into = beats - turn * Step.length
        func step(_ turn: Double) -> Step {
            steps[Int(turn.magnitude) % steps.count]
        }
        func pose(_ step: Step) -> Pose {
            step.pose(after: into, height: min(secondsPerBeat, 0.6) * min(secondsPerBeat, 0.6) * (1.6 + 0.8 * song.energy), landing: song.landing)
        }
        return .mix(pose(step(turn - 1)), pose(step(turn)), by: min(into, 1))
    }

    /// How a spirit holds itself.
    struct Pose: Equatable {
        /// How far it leans to the right, in degrees.
        var sway = 0.0
        /// How far it's pressed down, 0 to 1.
        var dip = 0.0
        /// How high it is off the ground and how far it has stepped to the right, in the units
        /// the spirits were modelled in.
        var hop = 0.0
        var shift = 0.0
        /// How far it has turned to the right, in radians. Only the eyes show it, so a little is a lot.
        var turn = 0.0

        /// - Parameter part: How far it's on its way from `old` to `new`, 0 to 1.
        static func mix(_ old: Pose, _ new: Pose, by part: Double) -> Pose {
            let part = part.smoothed
            func mix(_ value: KeyPath<Pose, Double>) -> Double {
                old[keyPath: value] + (new[keyPath: value] - old[keyPath: value]) * part
            }
            return Pose(sway: mix(\.sway), dip: mix(\.dip), hop: mix(\.hop), shift: mix(\.shift), turn: mix(\.turn))
        }

        /// A mix that turns the short way round.
        /// - Parameter off: How far `old` was turned from `new` when the change began. Which way is
        ///   shorter stays as it was then, however far a spin has come since.
        static func ease(_ old: Pose, _ new: Pose, off: Double, by part: Double) -> Pose {
            var pose = mix(old, new, by: part)
            pose.turn = new.turn + off.remainder(dividingBy: 2 * .pi) * (1 - part.smoothed)
            return pose
        }
    }
}

/// What spirits can dance. Each step takes eight beats and ends where it began.
enum Step {
    case rock, bob, twist, bounce, shuffle, spin

    static let length = 8.0
    static let calm: [Step] = [.rock, .bob, .twist]
    static let lively: [Step] = [.bounce, .shuffle, .twist, .spin]

    /// - Parameters:
    ///   - beats: How far into the step it is.
    ///   - height: How high a hop goes that takes one beat.
    ///   - landing: How hard it lands on each beat, 0 to 1.
    func pose(after beats: Double, height: Double, landing: Double) -> Groove.Pose {
        let phase = beats - beats.rounded(.down)
        let dip = landing * exp(-phase * 7) * (1 - exp(-phase * 40))
        let hop = landing * height * 4 * phase * (1 - phase)
        /// From one side to the other and back in twice as many beats, or in as many as given.
        func swing(_ beats: Double, in length: Double = 2) -> Double {
            cos(beats / length * 2 * .pi)
        }
        switch self {
        case .rock:
            return Groove.Pose(sway: 8 * swing(beats), dip: 0.6 * dip, shift: 0.08 * swing(beats))
        case .bob:
            // Down with the whole body on every beat, leaning one way for two and the other for two.
            return Groove.Pose(sway: 5 * swing(beats, in: 4), dip: 1.6 * dip, hop: 0.25 * hop)
        case .twist:
            return Groove.Pose(sway: -4 * swing(beats), dip: dip, hop: 0.4 * hop, turn: 0.3 * swing(beats))
        case .bounce:
            return Groove.Pose(sway: 5 * swing(beats), dip: 1.3 * dip, hop: hop)
        case .shuffle:
            // Two hops one way and two back.
            let way = swing(beats, in: 4)
            return Groove.Pose(sway: 5 * way, dip: dip, hop: 0.6 * hop, shift: 0.38 * way, turn: 0.2 * way)
        case .spin:
            // Three beats to wind up, and one in the air.
            guard beats.truncatingRemainder(dividingBy: 4) >= 3 else {
                return Groove.Pose(sway: 4 * swing(beats), dip: dip, hop: 0.7 * hop)
            }
            return Groove.Pose(sway: 4 * swing(beats), dip: dip, hop: 1.7 * hop, turn: 2 * .pi * phase.smoothed)
        }
    }
}

/// A groove easing over from the last one, so a new beat never makes a spirit jump.
struct Dance: Equatable {
    /// How long a change takes, in seconds.
    static let ease = 0.7

    private(set) var groove = Groove.resting
    private var last = Groove.resting
    private var changed = Date.distantPast

    mutating func turn(to groove: Groove, at time: Date) {
        let groove = groove.continuing(self.groove, at: time)
        guard groove != self.groove else {
            return
        }
        last = self.groove
        self.groove = groove
        changed = time
    }

    /// - Parameter lag: How many beats behind it is.
    func pose(at time: Date, lag: Double) -> Groove.Pose {
        let part = Self.part(since: changed, at: time)
        let new = groove.pose(at: time, lag: lag)
        guard part < 1 else {
            return new
        }
        let off = last.pose(at: changed, lag: lag).turn - groove.pose(at: changed, lag: lag).turn
        return .ease(last.pose(at: time, lag: lag), new, off: off, by: part)
    }

    /// How much of a change is done, 0 to 1.
    static func part(since start: Date, at time: Date) -> Double {
        min(max(time.timeIntervalSince(start) / ease, 0), 1)
    }
}

/// One spirit's part in a dance, from frame to frame: it eases in from standing still and into
/// falling behind, and remembers the notes it sent up, so they float on whatever changes.
@MainActor
final class Performer {
    private(set) var notes: [MusicNote] = []
    /// When it started to dance, and how far the dance was turned then, unless it stands still.
    private var joined: (time: Date, turn: Double)?
    private var lag = (from: 0.0, to: 0.0, changed: Date.distantPast)
    /// The last beat a note could leave on.
    private var beat = 0

    func rest() -> Groove.Pose {
        joined = nil
        notes = []
        return Groove.Pose()
    }

    /// - Parameters:
    ///   - lag: How many beats behind it dances.
    ///   - place: Which one in the row it is, so neighbours take turns sending notes up.
    ///   - colors: What notes that leave now can look like.
    func dance(to dance: Dance, at time: Date, lag: Double, place: Int, colors: [AlbumColor]) -> Groove.Pose {
        if joined == nil {
            self.lag = (lag, lag, time)
        } else if lag != self.lag.to {
            self.lag = (easedLag(at: time), lag, time)
        }
        let lag = easedLag(at: time)
        sendNotes(to: dance.groove, at: time, lag: lag, place: place, colors: colors)
        let pose = dance.pose(at: time, lag: lag)
        let start = joined ?? (time, pose.turn)
        joined = start
        return .ease(Groove.Pose(), pose, off: -start.turn, by: Dance.part(since: start.time, at: time))
    }

    private func easedLag(at time: Date) -> Double {
        lag.from + (lag.to - lag.from) * Dance.part(since: lag.changed, at: time).smoothed
    }

    /// One leaves on every other beat of a song, and a neighbour's on the beats between.
    private func sendNotes(to groove: Groove, at time: Date, lag: Double, place: Int, colors: [AlbumColor]) {
        let offset = place % 2
        let latest = Int(((groove.beats(at: time) - lag - Double(offset)) / 2).rounded(.down)) * 2 + offset
        if latest > beat {
            beat = latest
            if joined != nil, groove.song != nil {
                let count = latest / 2 + place
                notes.append(MusicNote(id: latest, count: count, color: colors.isEmpty ? nil : colors[count % colors.count], left: time))
            }
        }
        notes = notes.compactMap { $0.risen(at: time) }
    }
}

private extension Double {
    /// Slow at both ends, for a part from 0 to 1.
    var smoothed: Double {
        self * self * (3 - 2 * self)
    }
}
