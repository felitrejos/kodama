import Sprue
import SwiftUI

/// Where you name a speaker, dress its spirit and keep it out of the panel.
struct DressingRoom: View {
    let model: KodamaModel
    let speaker: KnownSpeaker
    let forget: () -> Void

    @State private var pointer: CGPoint?
    @State private var knocks = 0

    private static let height: CGFloat = 190
    private static let floor: CGFloat = 22

    var body: some View {
        let look = model.store.settings.look(of: speaker.id)
        scene(look)
        SettingCard {
            SettingRow(title: "Name") {
                TextField(speaker.macName, text: Binding(
                    get: { look.name ?? "" },
                    set: { name in dress { $0.rename(name) } }))
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("Name")
            }
            choices(.wood, Look.Wood.allCases, for: \.wood, in: look)
            choices(.rope, Look.Rope.allCases, for: \.rope, in: look)
            choices(.hat, [nil] + Look.Hat.allCases, for: \.hat, in: look)
        }
        .onChange(of: [look.wood.rawValue, look.rope.rawValue, look.hat?.rawValue]) { knocks += 1 }
        switch speaker.place {
        case .here(let output):
            SettingCard {
                SettingRow(title: "Show in the menu bar", help: "Lists it when you click the Kodama icon.") {
                    SettingSwitch(title: "Show in the menu bar", isOn: Binding(
                        get: { model.devices.listedOutputs.contains(output) },
                        set: { $0 ? model.rooms.show(output) : model.rooms.hide(output) }))
                }
            }
        case .away:
            SettingCard {
                SettingRow(title: "Not connected") {
                    Button("Forget", action: forget)
                        .accessibilityLabel("Forget \(speaker.name)")
                }
            }
        case .music:
            EmptyView()
        }
    }

    private static func unit(_ shape: SpiritShape) -> CGFloat {
        min(34, (height - floor - 14) / (shape.height + shape.headRadius * 0.9))
    }

    /// Everything the page shows as it opens.
    static func pictures(_ shape: SpiritShape, look: Look) -> [Art.Picture] {
        let woods = Look.Wood.allCases.map { Look(wood: $0, rope: look.rope) }
        let ropes = Look.Rope.allCases.map { Look(wood: look.wood, rope: $0) }
        let hats = Look.Hat.allCases.map { Look(wood: look.wood, rope: look.rope, hat: $0) }
        return Spirit.pictures(shape, unit: unit(shape), look: look)
            + (woods + ropes).flatMap { Spirit.pictures(Swatch.shape, unit: Swatch.bodyUnit, look: $0) }
            + hats.flatMap { Spirit.pictures(Swatch.shape, unit: Swatch.hatUnit, look: $0) }
    }

    private func scene(_ look: Look) -> some View {
        let shape = speaker.shape
        let unit = Self.unit(shape)
        return GeometryReader { geometry in
            let eyes = CGPoint(x: geometry.size.width / 2, y: geometry.size.height - Self.floor - (shape.height - shape.crownToEyes) * unit)
            LivingSpirit(
                shape: shape, unit: unit, look: look,
                target: pointer.map { CGPoint(x: $0.x - eyes.x, y: $0.y - eyes.y) }, knocks: knocks)
                .padding(.bottom, Self.floor)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: Self.height)
        .background { LivingForest() }
        .clipShape(.rect(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(.white.opacity(0.09))
        }
        .contentShape(.rect)
        .onContinuousHover { phase in
            if case .active(let location) = phase {
                pointer = location
            } else {
                pointer = nil
            }
        }
        .onTapGesture {
            Trackpad.tap()
            knocks += 1
        }
        .accessibilityHidden(true)
    }

    private func choices<Choice: Hashable>(_ part: Swatch.Part, _ all: [Choice], for choice: WritableKeyPath<Look, Choice>, in look: Look) -> some View {
        SettingRow(title: part.rawValue) {
            HStack(spacing: 9) {
                ForEach(all, id: \.self) { option in
                    Swatch(part: part, look: look.with(choice, option), isChosen: look[keyPath: choice] == option) {
                        dress { $0[keyPath: choice] = option }
                    }
                }
            }
        }
        .frame(height: 50)
    }

    private func dress(_ change: (inout Look) -> Void) {
        var look = model.store.settings.look(of: speaker.id)
        change(&look)
        model.store.settings.looks[speaker.id] = look == Look() ? nil : look
    }
}

/// One wood, rope or thing to wear, up close.
private struct Swatch: View {
    enum Part: String {
        case wood = "Wood", rope = "Rope", hat = "Wears"
    }

    static let shape = SpiritShape.bookshelf
    static let bodyUnit: CGFloat = 19
    static let hatUnit: CGFloat = 10

    let part: Part
    let look: Look
    let isChosen: Bool
    let choose: () -> Void

    private static let side: CGFloat = 29

    var body: some View {
        Button(action: choose) {
            closeUp
                .frame(width: Self.side, height: Self.side)
                .background(Color(red: 0.13, green: 0.17, blue: 0.14))
                .clipShape(.circle)
                .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
                .overlay(Circle().strokeBorder(isChosen ? Color.accentColor : .clear, lineWidth: 2).padding(-3.5))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(name.capitalized)
        .accessibilityLabel("\(part.rawValue): \(name)")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var name: String {
        switch part {
        case .wood: look.wood.rawValue
        case .rope: look.rope.rawValue
        case .hat: look.hat?.rawValue ?? "nothing"
        }
    }

    /// What it wears isn't always on its head.
    private var focus: CGFloat {
        switch look.hat {
        case .sprout: 14
        case .bell: -7
        default: 8
        }
    }

    @ViewBuilder private var closeUp: some View {
        switch part {
        case .wood:
            SpiritBody(shape: Self.shape, look: look, parts: [.wood], unit: Self.bodyUnit)
                .offset(y: 6)
        case .rope:
            SpiritBody(shape: Self.shape, look: look, parts: [.wood, .rope], unit: Self.bodyUnit)
                .offset(y: -16)
        case .hat:
            Spirit(shape: Self.shape, unit: Self.hatUnit, look: look)
                .offset(y: focus)
        }
    }
}
