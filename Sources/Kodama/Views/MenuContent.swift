import SwiftUI

/// The panel: the speakers in their clearing with a volume for each that plays, and the apps
/// one level down. The arrow keys move between things and change their volume, Return clicks
/// one and Escape goes back up, then closes the panel.
struct MenuContent: View {
    let model: KodamaModel

    @State private var highlight: String?
    @State private var showsApps = false
    @State private var showsHiddenApps = false
    @FocusState private var focused: Bool
    @Namespace private var glass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(Tour.self) private var tour: Tour?

    static let appsID = "apps"
    static let backID = "back"

    var body: some View {
        ScrollViewReader { proxy in
            GlassEffectContainer(spacing: 0) {
                VStack(spacing: Design.tileSpacing) {
                    if showsApps {
                        apps
                            .panelTile(cornerRadius: Design.panelCornerRadius)
                            .glassEffectID(Self.appsID, in: glass)
                    } else {
                        speakers
                            .panelTile(cornerRadius: Design.panelCornerRadius)
                            .glassEffectID("speakers", in: glass)
                        appsTile
                            .panelTile(cornerRadius: Design.tileCornerRadius)
                            .glassEffectID(Self.appsID, in: glass)
                    }
                }
            }
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onAppear { focused = true }
            .onChange(of: tour?.showsApps, initial: true) { _, shows in
                if let shows {
                    shows ? openApps() : closeApps()
                }
            }
            .onChange(of: tour?.highlight) { highlight = $1 }
            .onMoveCommand { move($0, proxy) }
            .onKeyPress(.return, action: activate)
            .onKeyPress(.escape, action: goBack)
        }
    }

    // MARK: - Speakers

    private var speakers: some View {
        VStack(alignment: .leading, spacing: 0) {
            SpeakerClearing(model: model, highlight: $highlight)
                .padding(Design.clearingInset)
            if let problem = model.problems.problem(about: .general)?.message {
                ProblemLabel(problem: problem)
                    .font(.subheadline)
                    .padding(.horizontal, Design.listInset + Design.rowInset)
                    .padding(.vertical, 6)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let problem = model.problems.problem(about: .align) {
                        AlignProblem(problem: problem)
                    }
                    ForEach(model.devices.listedOutputs.filter(hasRow)) { output in
                        SpeakerRow(model: model, output: output, highlight: $highlight)
                            .transition(.opacity)
                    }
                    ForEach(model.music.speakers.filter { $0.isSelected || $0.id == model.music.stubborn }) { speaker in
                        MusicSpeakerRow(music: model.music, speaker: speaker, highlight: $highlight)
                            .transition(.opacity)
                    }
                    ForEach(model.rooms.awaySpeakers) { speaker in
                        AwaySpeakerRow(model: model, speaker: speaker, highlight: $highlight)
                    }
                }
                .padding(.horizontal, Design.listInset)
                .padding(.bottom, Design.listInset)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .fadesWhenMoreIsBelow()
        }
        .animation(Design.animation(reducingMotion: reduceMotion), value: model.problems.current?.message)
    }

    /// Speakers that play have a volume, and one that can't play says why.
    private func hasRow(_ output: AudioDevice) -> Bool {
        model.rooms.isTicked(output) || SpeakerNote(model: model, output: output) != nil
    }

    // MARK: - Apps

    private var appsTile: some View {
        Button(action: openApps) {
            HStack(spacing: 8) {
                Text("Apps")
                    .fontWeight(.medium)
                Spacer()
                ForEach(model.mixer.visibleApps.filter(\.isPlaying).prefix(3)) { app in
                    Image(nsImage: app.icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 22, height: 22)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, Design.listInset + Design.rowInset)
            .frame(height: Design.tileHeight)
            .background {
                if highlight == Self.appsID {
                    Rectangle().fill(.quinary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .clipShape(.rect(cornerRadius: Design.tileCornerRadius))
        .toured(Self.appsID)
        .onHover { highlight = $0 ? Self.appsID : highlight == Self.appsID ? nil : highlight }
    }

    private var apps: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button(action: closeApps) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(.quaternary.opacity(highlight == Self.backID ? 1 : 0.6), in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .toured(Self.backID)
                .accessibilityLabel("Back to speakers")
                Text("Apps")
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(EdgeInsets(top: 10, leading: 12, bottom: 6, trailing: 12))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    let apps = model.mixer.visibleApps
                    if apps.isEmpty {
                        Text("Apps show up here while they play sound.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, Design.rowInset)
                            .padding(.vertical, Design.rowVerticalPadding)
                    }
                    ForEach(apps) { app in
                        AppRow(model: model, app: app, highlight: $highlight)
                    }
                    HiddenApps(model: model, isOpen: $showsHiddenApps.animation(Design.animation(reducingMotion: reduceMotion)), highlight: $highlight)
                }
                .padding(.horizontal, Design.listInset)
                .padding(.bottom, Design.listInset)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .fadesWhenMoreIsBelow()
        }
    }

    private func openApps() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            showsApps = true
            showsHiddenApps = false
            highlight = nil
        }
    }

    private func closeApps() {
        withAnimation(Design.animation(reducingMotion: reduceMotion)) {
            showsApps = false
            highlight = nil
        }
    }

    // MARK: - Keyboard

    /// What each thing does from the keyboard, in the order they're shown.
    private var choices: [KeyChoice] {
        if showsApps {
            var choices = [KeyChoice(id: Self.backID, activate: closeApps)] + model.mixer.visibleApps.map { app in
                KeyChoice(id: AppRow.id(app)) {
                    model.mixer.toggleMute(app)
                } adjust: { step in
                    model.mixer.changeVolume(of: app, by: step)
                }
            }
            let hidden = model.mixer.hiddenApps
            if !hidden.isEmpty {
                choices.append(KeyChoice(id: HiddenApps.id) { showsHiddenApps.toggle() })
            }
            if showsHiddenApps {
                choices += hidden.map { app in
                    KeyChoice(id: HiddenApps.rowID(app.id)) { model.mixer.show(appID: app.id) }
                }
            }
            return choices
        }
        var choices = model.devices.listedOutputs.map { output in
            KeyChoice(id: SpeakerRow.id(output)) {
                withAnimation(Design.animation(reducingMotion: reduceMotion)) {
                    model.rooms.toggle(output)
                }
            } adjust: { step in
                model.rooms.changeVolume(of: output, by: Float(step))
            }
        }
        choices += model.music.speakers.map { speaker in
            KeyChoice(id: MusicSpeakerRow.id(speaker)) {
                withAnimation(Design.animation(reducingMotion: reduceMotion)) {
                    model.music.toggle(speaker)
                }
            } adjust: { step in
                model.music.changeVolume(of: speaker, by: step)
            }
        }
        if model.alignment.isOffered {
            choices.append(KeyChoice(id: AlignButton.id, activate: model.alignment.calibrateOrCancel))
        }
        choices += model.rooms.awaySpeakers.filter { model.rooms.canUntick($0.uid) }.map { speaker in
            KeyChoice(id: AwaySpeakerRow.id(speaker)) {
                withAnimation(Design.animation(reducingMotion: reduceMotion)) {
                    model.rooms.untick(speaker.uid)
                }
            }
        }
        return choices + [KeyChoice(id: Self.appsID, activate: openApps)]
    }

    private func move(_ direction: MoveCommandDirection, _ proxy: ScrollViewProxy) {
        if direction == .left || direction == .right {
            choices.first { $0.id == highlight }?.adjust?(direction == .right ? Design.volumeStep : -Design.volumeStep)
            return
        }
        guard let next = RowSelection.next(after: highlight, in: choices.map(\.id), down: direction == .down) else {
            return
        }
        highlight = next
        proxy.scrollTo(Reveal(id: next))
    }

    private func activate() -> KeyPress.Result {
        guard let choice = choices.first(where: { $0.id == highlight }) else {
            return .ignored
        }
        choice.activate()
        return .handled
    }

    private func goBack() -> KeyPress.Result {
        guard showsApps else {
            return .ignored
        }
        closeApps()
        return .handled
    }
}

/// One thing as the keyboard sees it: Return runs `activate`, Left and Right call `adjust`.
private struct KeyChoice {
    let id: String
    let activate: () -> Void
    var adjust: ((Double) -> Void)?
}

private extension View {
    /// A piece of the panel on its own glass.
    func panelTile(cornerRadius: CGFloat) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .containerShape(.rect(cornerRadius: cornerRadius))
            .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }
}

#Preview("Together") {
    PanelView(height: Design.maxPanelHeight) { MenuContent(model: PreviewData.model()) }
}

#Preview("One speaker") {
    PanelView(height: Design.maxPanelHeight) { MenuContent(model: PreviewData.model(ticks: ["klipsch"])) }
}
