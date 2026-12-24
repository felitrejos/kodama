import SwiftUI

/// A speaker you ticked that isn't connected. It joins in again when it's back; clicking it
/// takes its tick off, unless that's the only tick, when it's no button.
struct AwaySpeakerRow: View {
    let model: KodamaModel
    let speaker: AwaySpeaker
    @Binding var highlight: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func id(_ speaker: AwaySpeaker) -> String {
        "away \(speaker.uid)"
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(speaker.name)
                .fontWeight(.medium)
                .truncationMode(.middle)
                .opacity(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Not connected")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .panelRow(Self.id(speaker), highlight: canUntick ? $highlight : .constant(nil))
        .disabled(!canUntick)
        .onTapGesture(perform: untick)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(speaker.name), not connected")
        .accessibilityHint(canUntick ? "Takes its tick off" : "")
        .accessibilityAddTraits(canUntick ? [.isButton, .isSelected] : .isSelected)
        .accessibilityAction { untick() }
    }

    private var canUntick: Bool {
        model.rooms.canUntick(speaker.uid)
    }

    private func untick() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            model.rooms.untick(speaker.uid)
        }
    }
}
