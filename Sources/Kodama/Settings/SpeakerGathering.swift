import SwiftUI

/// Every speaker Kodama knows, awake while it's connected, with a light on the one you
/// pointed at last. Poke one and it jumps, and it knocks from that speaker, or from the
/// Mac if Kodama can't play there. Take hold of one and it swings from the pointer; let go and
/// it lands with a knock and hops back. The others watch.
struct SpeakerGathering: View {
    let model: KodamaModel
    let lit: String?
    let light: (String) -> Void

    @State private var pointer: CGPoint?
    @State private var hovered: String?
    /// How far along a forest wider than the window you are.
    @State private var scrolled: CGFloat = 0
    @State private var scroll = ScrollPosition(edge: .leading)
    @State var play = Playground()
    /// Goes up with each one, to look away a while after the last.
    @State private var knocks = 0
    @State private var player = KnockPlayer()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let space = "gathering"
    private static let height: CGFloat = 168
    private static let floor: CGFloat = 20
    private static let inset: CGFloat = 20
    private static let unit: CGFloat = 21
    /// The smallest they get. With more than fit then, the forest scrolls.
    private static let smallestUnit: CGFloat = 14

    private struct Guest: Identifiable {
        let id: String
        let name: String
        let shape: SpiritShape
        let knock: (output: AudioDevice, gain: Float)?
        let look: Look
        let isAwake: Bool
        /// Where it stands.
        let home: CGPoint
        let unit: CGFloat

        /// How high it can go with its eyes still in the picture, in units.
        var room: Double {
            home.y / unit - shape.height * 0.8
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let shapes = model.knownSpeakers.map(\.shape)
            let width = max(geometry.size.width, SpiritRow.length(of: shapes) * Self.smallestUnit + 2 * Self.inset)
            let guests = guests(across: width)
            ScrollView(.horizontal) {
                stage(guests, width: width)
            }
            .scrollPosition($scroll)
            .scrollIndicators(.never)
            .scrollDisabled(width <= geometry.size.width)
            .onScrollGeometryChange(for: CGFloat.self, of: \.contentOffset.x) { scrolled = $1 }
            .onChange(of: lit) {
                // Not from under the pointer.
                guard pointer == nil, let guest = guests.first(where: { $0.id == lit }) else {
                    return
                }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) {
                    scroll.scrollTo(x: min(max(guest.home.x - geometry.size.width / 2, 0), width - geometry.size.width))
                }
            }
            ZStack {
                if let guest = guests.first(where: { $0.id == hovered }), play.star == nil {
                    let tallest = guests.map(\.shape.height).max() ?? 0
                    NameTag(name: guest.name, x: guest.home.x - scrolled, bottom: guest.home.y - tallest * guest.unit - 6)
                        .transition(.nameTag)
                }
            }
            .animation(.easeOut(duration: 0.12), value: hovered)
        }
        .frame(height: Self.height)
        .background { ClearingBackdrop() }
        .environment(\.colorScheme, .dark)
        .clipShape(.rect(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(.white.opacity(0.09))
                .allowsHitTesting(false)
        }
        .task(id: knocks) {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled {
                play.lookAway()
            }
        }
    }

    private func stage(_ guests: [Guest], width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if let guest = guests.first(where: { $0.id == lit }) {
                Sunbeam(width: guest.shape.width * guest.unit)
                    .frame(height: guest.home.y + 10)
                    .position(x: guest.home.x, y: (guest.home.y + 10) / 2)
                    .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.15), value: lit)
            }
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
        .frame(width: width, height: Self.height)
        .animation(reduceMotion ? nil : Design.animation, value: guests.map(\.id))
        .onChange(of: guests.map(\.id)) { play.keep(only: Set($1)) }
        .background { clock(guests, width: width) }
        .coordinateSpace(.named(Self.space))
        .onContinuousHover(coordinateSpace: .named(Self.space)) { phase in
            if case .active(let location) = phase {
                pointer = location
            } else {
                pointer = nil
            }
        }
    }

    private func guests(across width: CGFloat) -> [Guest] {
        let speakers = model.knownSpeakers
        let row = SpiritRow(speakers.map(\.shape), width: width - 2 * Self.inset, unit: Self.unit)
        return zip(speakers, row.centers).map { speaker, center in
            Guest(
                id: speaker.id, name: speaker.name, shape: speaker.shape, knock: model.knock(of: speaker),
                look: model.store.settings.look(of: speaker.id), isAwake: !speaker.isAway,
                home: CGPoint(x: Self.inset + center, y: Self.height - Self.floor), unit: row.unit)
        }
    }

    private func spirit(_ guest: Guest, among guests: [Guest]) -> some View {
        let puppet = play[guest.id]
        let side = guest.shape.ground * guest.shape.side * guest.unit
        let middle = UnitPoint(x: 0.5, y: 1 - guest.shape.height * guest.unit / 2 / side)
        return LivingSpirit(
            shape: guest.shape, unit: guest.unit, look: guest.look, isAwake: guest.isAwake,
            target: target(for: guest, puppet, among: guests), spin: puppet.spin, hasShadow: false)
            .contentShape(.rect)
            .gesture(carrying(guest))
            .onTapGesture { poke(guest) }
            .onHover { inside in
                if inside {
                    hovered = guest.id
                    light(guest.id)
                } else if hovered == guest.id {
                    hovered = nil
                }
            }
            .accessibilityElement()
            .accessibilityLabel("\(guest.name), \(guest.isAwake ? "connected" : "not connected")")
            .accessibilityAddTraits(guest.id == lit ? [.isButton, .isSelected] : .isButton)
            .accessibilityHint("Knocks on it")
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
        light(guest.id)
        play.poke(guest.id, room: reduceMotion ? nil : guest.room)
        Trackpad.tap()
        knock(guest)
    }

    private func knock(_ guest: Guest, strength: Double = 1) {
        knocks += 1
        if let (output, gain) = guest.knock {
            player.play(guest.shape, on: output, gain: gain * Float(strength))
        }
    }

    private func carrying(_ guest: Guest) -> some Gesture {
        func fromHome(_ point: CGPoint) -> CGPoint {
            CGPoint(x: (point.x - guest.home.x) / guest.unit, y: (guest.home.y - point.y) / guest.unit)
        }
        return DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
            .onChanged { drag in
                if play.carried != guest.id {
                    light(guest.id)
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

/// Light that falls between the trees onto whoever stands in it.
private struct Sunbeam: View {
    let width: CGFloat

    private static let light = Color(red: 1, green: 0.93, blue: 0.76)

    var body: some View {
        ZStack(alignment: .bottom) {
            Shaft()
                .fill(LinearGradient(colors: [Self.light.opacity(0.42), Self.light.opacity(0.1)], startPoint: .top, endPoint: .bottom))
                .blur(radius: 9)
                .padding(.bottom, 10)
            Ellipse()
                .fill(EllipticalGradient(colors: [Self.light.opacity(0.6), Self.light.opacity(0)]))
                .frame(height: 30)
        }
        .frame(width: width * 1.9)
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Shaft: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.midX + rect.width * 0.02, y: -20))
                path.addLine(to: CGPoint(x: rect.midX + rect.width * 0.34, y: -20))
                path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.12, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}
