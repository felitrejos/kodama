import SwiftUI

/// The volume of a speaker that plays, or what's wrong with one that can't.
struct SpeakerRow: View {
    let model: KodamaModel
    let output: AudioDevice
    @Binding var highlight: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func id(_ output: AudioDevice) -> String {
        "speaker \(output.uid)"
    }

    var body: some View {
        let note = SpeakerNote(model: model, output: output)
        HStack(spacing: 8) {
            SpeakerSymbol(symbol: output.symbolName, isActive: false)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.store.settings.name(of: output))
                    .fontWeight(.medium)
                    .truncationMode(.middle)
                    .opacity(model.rooms.isTicked(output) && !model.rooms.isWaiting(output) ? 1 : 0.7)
                if let note {
                    Text(note.text)
                        .font(.subheadline)
                        .foregroundStyle(note.isProblem ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let volume = model.rooms.volume(for: output) {
                CapsuleSlider(
                    value: Double(volume),
                    isMuted: model.rooms.isMuted(output),
                    showsGlyph: true,
                    onToggleMute: { model.rooms.toggleMute(output) },
                    onChange: { model.rooms.setVolume(Float($0), for: output, gestureStart: Float($1)) })
                    .frame(width: Design.sliderWidth)
                    .toured(Self.id(output) + " volume")
                    .transition(.opacity)
            }
        }
        .panelRow(Self.id(output), highlight: $highlight)
        .speakerActions(model: model, output: output)
        .accessibilityHidden(true)
        .animation(Design.animation(reducingMotion: reduceMotion), value: note)
    }
}

/// What there is to say about a speaker besides its name.
struct SpeakerNote: Equatable {
    let text: String
    let isProblem: Bool

    @MainActor
    init?(model: KodamaModel, output: AudioDevice) {
        if let problem = model.problems.problem(about: .speaker(uid: output.uid))?.message ?? model.rooms.holdReason(for: output) {
            text = problem
            isProblem = true
        } else if model.rooms.isWaiting(output) {
            text = "Waiting"
            isProblem = false
        } else if model.rooms.playsTogether, model.rooms.isTicked(output), model.engines.isCuttingOut(output) {
            text = "Cutting out"
            isProblem = true
        } else {
            return nil
        }
    }
}

/// The menu and the inspector a speaker has, on its spirit and on its row.
private struct SpeakerActions: ViewModifier {
    let model: KodamaModel
    let output: AudioDevice

    @State private var showsInspector = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .popover(isPresented: $showsInspector, arrowEdge: .leading) {
                DeviceInspector(model: model, output: output)
            }
            .contextMenu { actions }
            .accessibilityActions {
                if model.rooms.volume(for: output) != nil {
                    Button(model.rooms.isMuted(output) ? "Unmute" : "Mute") { model.rooms.toggleMute(output) }
                }
                actions
            }
    }

    @ViewBuilder private var actions: some View {
        Button("Play Only Here", systemImage: "speaker.wave.2") {
            withAnimation(Design.animation(reducingMotion: reduceMotion)) {
                model.playOnly(output)
            }
        }
        Divider()
        Button("Details…", systemImage: "info.circle") { showsInspector = true }
        Button("Hide from Kodama", systemImage: "eye.slash") {
            withAnimation(Design.animation(reducingMotion: reduceMotion)) {
                model.rooms.hide(output)
            }
        }
    }
}

extension View {
    func speakerActions(model: KodamaModel, output: AudioDevice) -> some View {
        modifier(SpeakerActions(model: model, output: output))
    }
}
