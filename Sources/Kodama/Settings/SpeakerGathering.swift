import SwiftUI

/// Every speaker Kodama knows, awake while it's connected. Poke one and it jumps, and you hear
/// it knock from that speaker. Pick one up and it swings from the pointer; let go and it lands
/// with a knock and hops back. The others watch.
struct SpeakerGathering: View {
    let model: KodamaModel

    @State private var pointer: CGPoint?
    @State var play = Playground()
    /// Goes up with each one, to look away a while after the last.
    @State private var knocks = 0
    @State private var player = KnockPlayer()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let space = "gathering"
    private static let height: CGFloat = 168
    private static let floor: CGFloat = 20
    private static let inset: CGFloat = 20

    private struct Guest: Identifiable {
        let id: String
        let name: String
        let shape: SpiritShape
        /// Nil while it's away.
        let output: AudioDevice?
        /// Where it stands.
        var home = CGPoint.zero
        var unit: CGFloat = 1

        /// How high it can go with its eyes still in the picture, in units.
        var room: Double {
            home.y / unit - shape.height * 0.8
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let guests = guests(in: geometry.size)
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(guests) { guest in
                    let puppet = play[guest.id]
                    SpiritShadow(shape: guest.shape, unit: guest.unit, height: puppet.height)
                        .position(x: guest.home.x + puppet.x * guest.unit, y: guest.home.y)
                }
                ForEach(guests) { guest in
                    spirit(guest, among: guests)
                        .zIndex(play.grips[guest.id] == nil ? 0 : 1)
                }
            }
            .animation(Design.animation, value: guests.map(\.id))
            .onChange(of: guests.map(\.id)) { play.keep(only: Set($1)) }
            .background { clock(guests, width: geometry.size.width) }
        }
        .frame(height: Self.height)
        .background { ClearingBackdrop() }
        .clipShape(.rect(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(.white.opacity(0.09))
                .allowsHitTesting(false)
        }
        .coordinateSpace(.named(Self.space))
        .onContinuousHover(coordinateSpace: .named(Self.space)) { phase in
            if case .active(let location) = phase {
                pointer = location
            } else {
                pointer = nil
            }
        }
        .task(id: knocks) {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled {
                play.lookAway()
            }
        }
    }

    private func guests(in size: CGSize) -> [Guest] {
        var guests = model.devices.outputs.map { Guest(id: $0.uid, name: $0.name, shape: $0.spirit, output: $0) }
            + model.rooms.absentSpeakers.map { speaker in
                Guest(id: speaker.uid, name: speaker.name, shape: SpiritShape(named: speaker.name, uid: speaker.uid), output: nil)
            }
        guests = Array(guests.prefix(8))
        let row = SpiritRow(guests.map(\.shape), width: size.width - 2 * Self.inset, unit: 21)
        for index in guests.indices {
            guests[index].home = CGPoint(x: Self.inset + row.centers[index], y: size.height - Self.floor)
            guests[index].unit = row.unit
        }
        return guests
    }

    private func spirit(_ guest: Guest, among guests: [Guest]) -> some View {
        let puppet = play[guest.id]
        let side = guest.shape.ground * guest.shape.side * guest.unit
        let middle = UnitPoint(x: 0.5, y: 1 - guest.shape.height * guest.unit / 2 / side)
        return LivingSpirit(
            shape: guest.shape, unit: guest.unit, isAwake: guest.output != nil,
            target: target(for: guest, puppet, among: guests), spin: puppet.spin, hasShadow: false)
            .contentShape(.rect)
            .gesture(carrying(guest))
            .onTapGesture { poke(guest) }
            .help(guest.name)
            .accessibilityElement()
            .accessibilityLabel("\(guest.name), \(guest.output == nil ? "not connected" : "connected")")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(guest.output == nil ? "Makes its spirit jump" : "Plays a knock through it")
            .accessibilityAction { poke(guest) }
            .scaleEffect(x: 1 + puppet.squash.value * 0.7, y: 1 - puppet.squash.value, anchor: .bottom)
            .rotationEffect(.radians(puppet.roll), anchor: middle)
            .rotationEffect(.radians(puppet.swing.value), anchor: swingPoint(of: guest, side: side))
            .position(
                x: guest.home.x + puppet.x * guest.unit,
                y: guest.home.y - puppet.height * guest.unit - side / 2)
    }

    /// It swings from where the pointer took hold of it, and on the ground it rocks on its foot.
    private func swingPoint(of guest: Guest, side: CGFloat) -> UnitPoint {
        guard let grip = play.grips[guest.id] else {
            return .bottom
        }
        return UnitPoint(x: 0.5 + grip.x / guest.shape.width, y: 1 - grip.y * guest.unit / side)
    }

    /// The one you're playing with looks where it's going, and the others look at it, else at
    /// the pointer. From between its eyes.
    private func target(for guest: Guest, _ puppet: Puppet, among guests: [Guest]) -> CGPoint? {
        if guest.id == play.star {
            let isFlying = puppet.isHeld || puppet.x != 0
            return isFlying ? CGPoint(x: puppet.velocity.x * 6, y: -puppet.velocity.y * 6) : nil
        }
        let eyes = CGPoint(x: guest.home.x, y: eyeLine(of: guest))
        guard let other = guests.first(where: { $0.id == play.star }) else {
            return pointer.map { CGPoint(x: $0.x - eyes.x, y: $0.y - eyes.y) }
        }
        let its = play[other.id]
        return CGPoint(x: other.home.x + its.x * other.unit - eyes.x, y: eyeLine(of: other) - its.height * other.unit - eyes.y)
    }

    private func eyeLine(of guest: Guest) -> CGFloat {
        guest.home.y - (guest.shape.ground - guest.shape.eyeLine) * guest.shape.side * guest.unit
    }

    // MARK: - Playing

    private func poke(_ guest: Guest) {
        play.poke(guest.id, room: reduceMotion ? nil : guest.room)
        Trackpad.tap()
        knock(guest)
    }

    private func knock(_ guest: Guest, strength: Double = 1) {
        knocks += 1
        if let output = guest.output {
            player.play(guest.shape, on: output, gain: (model.devices.kodamaGains[output.uid] ?? 1) * Float(strength))
        }
    }

    private func carrying(_ guest: Guest) -> some Gesture {
        func fromHome(_ point: CGPoint) -> CGPoint {
            CGPoint(x: (point.x - guest.home.x) / guest.unit, y: (guest.home.y - point.y) / guest.unit)
        }
        return DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
            .onChanged { drag in
                if play.carried != guest.id {
                    let (start, puppet) = (fromHome(drag.startLocation), play[guest.id])
                    play.pickUp(guest.id, at: CGPoint(x: start.x - puppet.x, y: start.y - puppet.height))
                    Trackpad.tap()
                }
                play.carry(to: fromHome(drag.location), room: guest.room)
            }
            .onEnded { _ in
                play.letGo(falls: !reduceMotion)
                // They watch it a little longer.
                knocks += 1
            }
    }

    /// Runs only while something moves.
    private func clock(_ guests: [Guest], width: CGFloat) -> some View {
        TimelineView(.animation(paused: !play.isMoving)) { timeline in
            Color.clear.onChange(of: timeline.date) { before, now in
                // After a pause the first frame would count all of it.
                let time = min(now.timeIntervalSince(before), 1 / 30)
                for guest in guests {
                    let half = guest.shape.width * guest.unit / 2
                    let reach = ((half - guest.home.x) / guest.unit)...((width - half - guest.home.x) / guest.unit)
                    if let impact = play.advance(guest.id, by: time, within: reach) {
                        Trackpad.tap()
                        knock(guest, strength: 0.4 + 0.6 * impact)
                    }
                }
            }
        }
    }
}
