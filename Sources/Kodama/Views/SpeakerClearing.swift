import SwiftUI

/// The speakers as spirits in their clearing: awake where you hear sound, asleep where you
/// don't. Clicking one wakes it or sends it to sleep, and Option-click plays through it alone.
/// The AirPlay speakers Apple Music can play to stand after them.
struct SpeakerClearing: View {
    let model: KodamaModel
    @Binding var highlight: String?

    @State private var pointer: CGPoint?
    /// How often each speaker was woken, by UID; its spirit hops each time.
    @State private var knocks: [String: Int] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(Tour.self) private var tour: Tour?

    private static let space = "clearing"
    private static let height: CGFloat = 146
    private static let unit: CGFloat = 18
    private static let floor: CGFloat = 14
    private static let inset: CGFloat = 16

    var body: some View {
        GeometryReader { geometry in
            let outputs = model.devices.listedOutputs
            let musicSpeakers = model.music.speakers
            let shapes = outputs.map(\.spirit) + musicSpeakers.map(\.spirit)
            let names = outputs.map(model.store.settings.name(of:)) + musicSpeakers.map { model.store.settings.name(of: $0.id, onMac: $0.name) }
            let ids = outputs.map(SpeakerRow.id) + musicSpeakers.map(MusicSpeakerRow.id)
            let row = SpiritRow(shapes, width: geometry.size.width - 2 * Self.inset, unit: Self.unit)
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(Array(outputs.enumerated()), id: \.element.uid) { index, output in
                    let shape = output.spirit
                    let foot = CGPoint(x: Self.inset + row.centers[index], y: geometry.size.height - Self.floor)
                    SpeakerSpirit(
                        model: model, output: output, unit: row.unit, ceiling: geometry.size.height - Self.floor,
                        target: target(for: shape, foot: foot, unit: row.unit, others: outputs, row: row),
                        isAloft: model.isNew(output) && !reduceMotion, knocks: knocks[output.uid, default: 0], lag: Double(index) * 0.23, knock: { knock(output) }, highlight: $highlight)
                        .position(x: foot.x, y: foot.y - shape.ground * shape.side * row.unit / 2)
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .bottom).combined(with: .opacity)))
                }
                ForEach(Array(musicSpeakers.enumerated()), id: \.element.id) { index, speaker in
                    let shape = speaker.spirit
                    let foot = CGPoint(x: Self.inset + row.centers[outputs.count + index], y: geometry.size.height - Self.floor)
                    MusicSpirit(
                        model: model, speaker: speaker, unit: row.unit,
                        target: target(for: shape, foot: foot, unit: row.unit, others: outputs, row: row), highlight: $highlight)
                        .position(x: foot.x, y: foot.y - shape.ground * shape.side * row.unit / 2)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if let index = ids.firstIndex(where: { $0 == highlight }) {
                    let neighbours = shapes[max(index - 1, 0)...min(index + 1, shapes.count - 1)]
                    let tallest = neighbours.map(\.height).max() ?? 0
                    NameTag(
                        name: names[index], symbol: index < outputs.count ? nil : musicSpeakers[index - outputs.count].symbolName, x: Self.inset + row.centers[index],
                        bottom: geometry.size.height - Self.floor - tallest * row.unit - 6,
                        reserved: model.alignment.isOffered ? AlignButton.reservedSize : .zero)
                        .transition(.nameTag)
                }
            }
            .animation(Design.animation(reducingMotion: reduceMotion), value: ids)
            .animation(.easeOut(duration: 0.12), value: highlight)
        }
        .frame(height: Self.height)
        .background { LivingForest() }
        .overlay(alignment: .topTrailing) {
            if model.alignment.isOffered {
                AlignButton(model: model, highlight: $highlight)
                    .padding(8)
                    .transition(.opacity)
            }
        }
        .clipShape(.rect(cornerRadius: Design.clearingCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Design.clearingCornerRadius)
                .strokeBorder(.white.opacity(0.09))
                .allowsHitTesting(false)
        }
        .environment(\.colorScheme, .dark)
        .coordinateSpace(.named(Self.space))
        .onContinuousHover(coordinateSpace: .named(Self.space)) { phase in
            if case .active(let location) = phase {
                pointer = location
            } else {
                pointer = nil
            }
        }
        .animation(Design.animation(reducingMotion: reduceMotion), value: model.alignment.isOffered)
    }

    /// Spirits look at the one being timed, else at the pointer.
    private func target(for shape: SpiritShape, foot: CGPoint, unit: CGFloat, others: [AudioDevice], row: SpiritRow) -> CGPoint? {
        let eyes = CGPoint(x: foot.x, y: foot.y - (shape.ground - shape.eyeLine) * shape.side * unit)
        if let timed = model.alignment.calibration?.output, let index = others.firstIndex(of: timed) {
            let center = Self.inset + row.centers[index]
            return center == foot.x ? nil : CGPoint(x: center - eyes.x, y: 0)
        }
        let toured = tour?.pointer.map { CGPoint(x: $0.x - Design.clearingInset, y: $0.y - Design.clearingInset) }
        return (pointer ?? toured).map { CGPoint(x: $0.x - eyes.x, y: $0.y - eyes.y) }
    }

    private func knock(_ output: AudioDevice) {
        knocks[output.uid, default: 0] += 1
    }
}

/// One speaker's spirit, and everything you can do with the speaker.
private struct SpeakerSpirit: View {
    let model: KodamaModel
    let output: AudioDevice
    let unit: CGFloat
    /// How far the top of the clearing is above its foot.
    let ceiling: CGFloat
    let target: CGPoint?
    /// Whether it still has to drop onto its place.
    @State var isAloft: Bool
    let knocks: Int
    /// How far behind the first spirit it dances until the speakers are aligned, in turns.
    let lag: Double
    let knock: () -> Void
    @Binding var highlight: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Sway(dance: model.beats.dance, isMoving: isActive && !isWaiting && !isAloft && isMusicPlaying && !reduceMotion, lag: [.aligned, .inStep].contains(model.alignment.status) ? 0 : lag) {
            LivingSpirit(
                shape: output.spirit, unit: unit, look: model.store.settings.look(of: output.uid), isAwake: isAloft || isActive && !isWaiting,
                target: isAloft ? nil : target, knocks: knocks, height: isAloft ? 100 : 0)
        }
        .modifier(Arrival(shape: output.spirit, unit: unit, ceiling: ceiling, isAloft: $isAloft))
        .onChange(of: isAloft, initial: true) {
            if !isAloft {
                model.see(output)
            }
        }
        .contentShape(.rect)
        .toured(Tour.spirit(output))
        .onHover { inside in
            if inside {
                highlight = SpeakerRow.id(output)
            } else if highlight == SpeakerRow.id(output) {
                highlight = nil
            }
        }
        .onTapGesture(perform: click)
        .speakerActions(model: model, output: output)
        .onChange(of: isActive) { _, wakes in
            if wakes {
                knock()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(volumeDescription)
        .accessibilityHint(hint)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.rooms.toggle(output) }
        .accessibilityAdjustableAction { direction in
            model.rooms.changeVolume(of: output, by: Float(direction == .increment ? Design.volumeStep : -Design.volumeStep))
        }
    }

    private var isMusicPlaying: Bool {
        model.mixer.apps.contains(where: \.isPlaying) || model.music.playsOnMac
    }

    private var isActive: Bool {
        model.rooms.isTicked(output)
    }

    private var isWaiting: Bool {
        model.rooms.isWaiting(output)
    }

    private var accessibilityLabel: String {
        let name = model.store.settings.name(of: output)
        return SpeakerNote(model: model, output: output).map { "\(name), \($0.text)" } ?? name
    }

    private var volumeDescription: String {
        guard let volume = model.rooms.volume(for: output) else {
            return ""
        }
        return model.rooms.isMuted(output) ? "Muted" : Double(volume).formatted(.percent.precision(.fractionLength(0)))
    }

    private var hint: String {
        guard isActive else {
            return "Plays through it too"
        }
        guard model.rooms.canUntick(output.uid) else {
            return ""
        }
        return isWaiting ? "Takes its tick off" : "Stops playing through it"
    }

    private func click() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            if NSEvent.modifierFlags.contains(.option) {
                model.playOnly(output)
            } else if isActive, !model.rooms.canUntick(output.uid) {
                // The last one awake stays awake, but still feels the knock.
                knock()
            } else {
                model.rooms.toggle(output)
            }
        }
    }
}

/// Rocks its content on its foot while music plays. The angle comes from the clock, so every
/// spirit playing rocks in step with the others, or `lag` turns behind.
struct Sway<Content: View>: View {
    let dance: Dance
    let isMoving: Bool
    let lag: Double
    @ViewBuilder let content: Content

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !isMoving)) { context in
            let pose = isMoving ? dance.pose(at: context.date, lag: lag) : (sway: 0, dip: 0)
            content
                .scaleEffect(x: 1 + 0.05 * pose.dip, y: 1 - 0.07 * pose.dip, anchor: .bottom)
                .rotationEffect(.degrees(2.8 * pose.sway), anchor: .bottom)
                .animation(isMoving ? nil : .spring(duration: 0.6), value: isMoving)
        }
    }
}

extension AnyTransition {
    /// Fades in and goes at once, so a quick sweep over the spirits never shows two names.
    static var nameTag: AnyTransition {
        .asymmetric(insertion: .opacity, removal: .identity)
    }
}

/// A speaker's name over its spirit's head, kept inside the picture and clear of Align.
struct NameTag: View {
    let name: String
    /// Tells an AirPlay speaker from the others.
    var symbol: String?
    let x: CGFloat
    let bottom: CGFloat
    var reserved = CGSize.zero

    var body: some View {
        Placed(x: x, bottom: max(bottom, 30), reserved: reserved) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .symbolRenderingMode(.monochrome)
                        .font(.system(size: 9))
                }
                Text(name)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 9)
            .frame(height: 22)
            .glassEffect(.regular, in: .capsule)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Placed: Layout {
        let x: CGFloat
        let bottom: CGFloat
        let reserved: CGSize

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
            proposal.replacingUnspecifiedDimensions()
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
            let top = bottom - subviews[0].sizeThatFits(.unspecified).height
            let end = bounds.width - 8 - (top < reserved.height ? reserved.width : 0)
            let size = subviews[0].sizeThatFits(ProposedViewSize(width: end - 8, height: nil))
            let left = min(max(x - size.width / 2, 8), end - size.width)
            subviews[0].place(at: CGPoint(x: bounds.minX + left, y: bounds.minY + bottom - size.height), proposal: ProposedViewSize(size))
        }
    }
}
