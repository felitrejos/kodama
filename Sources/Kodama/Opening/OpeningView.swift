import SwiftUI

/// The opening's stage, over the whole screen.
struct OpeningView: View {
    let opening: Opening
    /// Where the menu bar icon is on the stage, and how tall.
    let icon: CGRect
    /// Whether a knock would make no sound.
    let isSilent: () -> Bool

    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let layout = StageLayout(size: size, reach: opening.reach)
            let unit = layout.unit
            ZStack {
                ForestArrival(warmth: opening.warmth.value, progress: opening.arrival, origin: CGPoint(x: size.width / 2, y: layout.floor))
                title(size)
                ForEach(opening.actors.sorted { $0.distance > $1.distance }) { actor in
                    spirit(actor, on: layout)
                }
                ForEach(opening.actors) { actor in
                    label(actor)
                        .position(x: size.width / 2 + actor.x * unit, y: layout.floor + 40)
                }
                prompt
                    .position(x: size.width / 2, y: size.height * 0.94)
            }
            .contentShape(.rect)
            .onContinuousHover { phase in
                if case .active(let point) = phase {
                    opening.pointer = ((point.x - size.width / 2) / unit, (layout.floor - point.y) / unit)
                } else {
                    opening.pointer = nil
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .animation(.easeInOut(duration: 0.45), value: opening.step)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onKeyPress(keys: [.space, .return]) { _ in
            opening.step == .echoed ? opening.lineUp() : opening.knock(on: opening.actors[0].id)
            return .handled
        }
    }

    private func spirit(_ actor: StageActor, on layout: StageLayout) -> some View {
        let unit = layout.unit
        let (foot, scale) = layout.foot(x: actor.x, distance: actor.distance)
        let away = flight(of: actor, from: foot, unit: unit)
        var pose = actor.pose
        pose.warmth = opening.warmth.value
        return StagedSpirit(actor: actor, pose: pose, unit: unit, hasShadow: !away.isFlying)
            .scaleEffect(scale * away.scale, anchor: .bottom)
            // The mist lies between you and what's far.
            .opacity(min((1 - actor.distance) * 4, 1))
            .brightness(-0.25 * actor.distance)
            .contentShape(.rect)
            .onTapGesture { opening.knock(on: actor.id) }
            .accessibilityElement()
            .accessibilityLabel(actor.name)
            .accessibilityHint(opening.canKnock ? "Knocks on it" : "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { opening.knock(on: actor.id) }
            .accessibilityHidden(actor.distance > 0)
            .position(x: away.foot.x, y: away.foot.y - actor.shape.ground * actor.shape.side * unit / 2)
    }

    /// The way up to the menu bar: thrown just hard enough to stop rising at the icon.
    private func flight(of actor: StageActor, from foot: CGPoint, unit: CGFloat) -> (foot: CGPoint, scale: CGFloat, isFlying: Bool) {
        guard let time = opening.flight, actor.id == opening.traveller.id else {
            return (foot, 1, false)
        }
        let climbed = 1 - (1 - time) * (1 - time)
        let end = icon.height / (actor.shape.height * unit)
        return (
            CGPoint(x: foot.x + (icon.midX - foot.x) * time, y: foot.y + (icon.maxY - foot.y) * climbed),
            pow(end, time),
            true
        )
    }

    // MARK: - Words

    @ViewBuilder private func title(_ size: CGSize) -> some View {
        if opening.warmth.target > 0 {
            Text("Kodama")
                .font(.system(size: min(size.height * 0.11, 120), weight: .semibold))
                .tracking(-2)
                .foregroundStyle(.white)
                .opacity(opening.step == .leaving || opening.step == .over ? 0 : opening.warmth.value)
                .position(x: size.width / 2, y: size.height * (0.27 - 0.02 * opening.warmth.value))
        }
    }

    @ViewBuilder private func label(_ actor: StageActor) -> some View {
        let isShown = actor.isHome && ![.peeking, .falling, .landed, .alone, .together, .leaving, .over].contains(opening.step)
        VStack(spacing: 3) {
            Text(actor.name)
                .foregroundStyle(.white.opacity(0.7))
            if let lateness = opening.lateness[actor.id] {
                Text(lateness < 0.0005 ? "First" : "+\((lateness * 1000).formatted(.number.precision(.fractionLength(0)))) ms")
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .transition(.opacity)
            }
        }
        .font(.system(size: 12, weight: .medium))
        .lineLimit(1)
        .fixedSize()
        .frame(height: 34, alignment: .top)
        .opacity(isShown ? 1 : 0)
        .animation(.easeInOut(duration: 0.4), value: isShown)
        .accessibilityHidden(!isShown)
    }

    @ViewBuilder private var prompt: some View {
        Group {
            switch opening.step {
            case .alone:
                Text(isSilent() ? "Turn your sound up, then knock" : "Knock")
            case .gathered:
                Text("Knock again")
            case .echoed:
                Button(action: opening.lineUp) {
                    Text("Line them up")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.extraLarge)
                .tint(Color.rope)
            case .listening:
                Text("Listening to each one")
            case .linedUp:
                Text("Knock once more")
            default:
                EmptyView()
            }
        }
        .font(.system(size: 17, weight: .medium))
        .foregroundStyle(.white.opacity(0.9))
        .transition(.opacity)
    }
}

/// A spirit as its actor holds itself: squashed, leaning, upside down or in the air.
struct StagedSpirit: View {
    let actor: StageActor
    var look = Look()
    let pose: SpiritPose
    let unit: CGFloat
    let hasShadow: Bool

    var body: some View {
        Spirit(shape: actor.shape, unit: unit, look: look, pose: pose, height: hasShadow ? actor.height : 100)
            .scaleEffect(x: 1 + actor.squash.value * 0.7, y: 1 - actor.squash.value, anchor: .bottom)
            .rotationEffect(.radians(actor.lean.value * 0.12), anchor: .bottom)
            .rotationEffect(.radians(actor.roll), anchor: UnitPoint(x: 0.5, y: 1 - actor.shape.height / (2 * actor.shape.ground * actor.shape.side)))
            .offset(y: -actor.height * unit)
    }
}
