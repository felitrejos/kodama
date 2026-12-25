import ServiceManagement
import SwiftUI

/// The sections of Settings.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general = "General"
    case speakers = "Speakers"
    case about = "About"

    var id: Self { self }

    var tile: SymbolTile {
        switch self {
        case .general: SymbolTile(symbol: "gearshape.fill", colors: SymbolTile.stone)
        case .speakers: SymbolTile(symbol: "hifispeaker.fill", colors: [Color(red: 0.98, green: 0.50, blue: 0.36), Color(red: 0.88, green: 0.24, blue: 0.13)])
        case .about: SymbolTile(symbol: "info.circle.fill", colors: SymbolTile.stone)
        }
    }
}

struct SettingsView: View {
    static let size = CGSize(width: 620, height: 560)
    private static let top: CGFloat = 53
    private static let inset: CGFloat = 16
    private static let tileSide: CGFloat = 22
    private static let sidebarWidth: CGFloat = 224
    private static let pageWidth = size.width - sidebarWidth - 1

    let model: KodamaModel
    let updates: any Updates
    let playWelcome: () -> Void
    @State var pane = SettingsPane.general
    /// The speaker whose spirit you're dressing, on its page over Speakers.
    @State var dressed: String?

    /// Stays on its page on the way out.
    @State private var lastDressed: String?
    @State private var swipe = Swipe(width: pageWidth)
    /// Gets a speaker's page ready to slide in.
    @State private var opening: Task<Void, Never>?
    @Environment(\.swipeInput) private var swipeInput
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var isActive
    @FocusState private var isSidebarFocused: Bool
    @State private var tabbedToSidebar = false

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .padding(.top, Self.top)
                .frame(width: Self.sidebarWidth)
                .frame(maxHeight: .infinity, alignment: .top)
            SettingsColor.divider
                .frame(width: 1)
            page
                .frame(width: Self.pageWidth)
                .clipped()
        }
        .navigationTitle(pane.rawValue)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(SettingsPane.allCases) { pane in
                if pane == .about {
                    Text("Kodama")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .opacity(isActive ? 1 : 0.5)
                        .padding(.leading, 20)
                        .frame(height: 42)
                }
                item(pane)
            }
        }
        .focusable()
        .focused($isSidebarFocused)
        .onChange(of: isSidebarFocused) {
            tabbedToSidebar = isSidebarFocused && NSApp.currentEvent?.type == .keyDown
        }
        .focusEffectDisabled()
        .onMoveCommand { direction in
            let step = direction == .down ? 1 : direction == .up ? -1 : 0
            let next = SettingsPane.allCases.firstIndex(of: pane)! + step
            if SettingsPane.allCases.indices.contains(next) {
                choose(SettingsPane.allCases[next])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings sections")
    }

    private func item(_ pane: SettingsPane) -> some View {
        let isSelected = pane == self.pane
        let shape = RoundedRectangle(cornerRadius: 11)
        return Button {
            choose(pane)
        } label: {
            HStack(spacing: 6) {
                pane.tile
                Text(pane.rawValue)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .opacity(isActive ? 1 : 0.5)
                Spacer(minLength: 0)
            }
            .padding(.leading, 8)
            .frame(height: 38)
            .background(isSelected ? SettingsColor.selection : .clear, in: shape)
            .overlay {
                if isSelected, tabbedToSidebar {
                    shape.strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .padding(.horizontal, 12)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Another section opens at once; the one showing slides back from the page over it.
    private func choose(_ pane: SettingsPane) {
        opening?.cancel()
        if pane == self.pane {
            goBack()
        } else {
            self.pane = pane
            dressed = nil
        }
    }

    private func open(_ speaker: KnownSpeaker) {
        opening?.cancel()
        opening = Task {
            await Art.prepare(DressingRoom.pictures(speaker.shape, look: model.store.settings.look(of: speaker.id)))
            guard !Task.isCancelled, model.knownSpeakers.contains(where: { $0.id == speaker.id }) else {
                return
            }
            withAnimation(motion) {
                dressed = speaker.id
            }
        }
    }

    private func goBack() {
        withAnimation(motion) {
            dressed = nil
        }
    }

    /// Its spirit leaves the forest once you're back there to see it.
    private func forget(_ speaker: KnownSpeaker) {
        withAnimation(motion) {
            dressed = nil
        } completion: {
            withAnimation(reduceMotion ? nil : Design.animation) {
                model.rooms.forget(speaker.id)
            }
        }
    }

    private var motion: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : Swipe.settle
    }

    private var page: some View {
        let known = model.knownSpeakers
        let speaker = known.first { $0.id == dressed }
        return Pages(swiped: speaker == nil ? 1 : swipe.progress ?? 0, width: Self.pageWidth, reduced: reduceMotion) {
            scrolling {
                switch pane {
                case .general: GeneralPane(model: model, playWelcome: playWelcome)
                case .speakers: SpeakersPane(model: model, dress: open)
                case .about: AboutPane(updates: updates)
                }
            }
            .id(pane)
            .overlay(alignment: .topLeading) {
                title(pane.rawValue)
                    .modifier(Pinned(held: 1))
                    .padding(EdgeInsets(top: 14, leading: Self.inset + Self.tileSide + 9, bottom: 0, trailing: Self.inset))
            }
            .allowsHitTesting(speaker == nil)
            .accessibilityHidden(speaker != nil)
        } child: {
            if let shown = known.first(where: { $0.id == dressed ?? lastDressed }) {
                scrolling {
                    DressingRoom(model: model, speaker: shown) { forget(shown) }
                }
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        Crumb()
                            .frame(width: 30)
                        title(shown.name)
                            .modifier(Pinned(held: 0.15))
                    }
                    .padding(EdgeInsets(top: 14, leading: Self.inset + Self.tileSide, bottom: 0, trailing: Self.inset))
                }
                .allowsHitTesting(speaker != nil)
                .accessibilityHidden(speaker == nil)
            }
        } tile: {
            Group {
                if speaker == nil {
                    pane.tile
                        .accessibilityHidden(true)
                } else {
                    BackTile(pane: pane, action: goBack)
                }
            }
            .transition(.identity)
            .padding(.leading, Self.inset)
            .padding(.top, 14)
        }
        .onChange(of: dressed, initial: true) {
            lastDressed = dressed ?? lastDressed
        }
        .onChange(of: speaker == nil) {
            if speaker == nil {
                dressed = nil
            }
        }
        .onAppear {
            swipeInput?.follow = { swipe.follow($0, canGoBack: dressed != nil) { dressed = nil } }
        }
        .onDisappear {
            swipeInput?.follow = nil
        }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .lineLimit(1)
            .truncationMode(.middle)
            .opacity(isActive ? 1 : 0.5)
            .frame(height: Self.tileSide)
            .accessibilityAddTraits(.isHeader)
    }

    private func scrolling(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content()
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .font(.system(size: 13))
            .padding(.horizontal, Self.inset)
            .padding(.top, Self.top)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.never)
        .mask {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: 32)
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.top - 32)
                Color.black
            }
        }
    }
}

/// A section's tile while a page is over it. It turns into an arrow under the pointer.
private struct BackTile: View {
    let pane: SettingsPane
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            SymbolTile(symbol: isHovered ? "chevron.backward" : pane.tile.symbol, colors: pane.tile.colors)
                .contentTransition(.symbolEffect(.replace))
                .animation(Design.animation, value: isHovered)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .keyboardShortcut(.cancelAction)
        .help("Back to \(pane.rawValue)")
        .accessibilityLabel("Back to \(pane.rawValue)")
    }
}

// MARK: - General

private struct GeneralPane: View {
    let model: KodamaModel
    let playWelcome: () -> Void

    var body: some View {
        SettingSection(title: "Menu Bar Icon") {
            SettingCard {
                HStack(spacing: 11) {
                    MenuBarIconChoice(title: "Plain", redRope: false, model: model)
                    MenuBarIconChoice(title: "Red rope", redRope: true, model: model)
                }
                .padding(.horizontal, 11.5)
                .padding(.top, 12)
                .padding(.bottom, 10)
            }
        }
        SettingCard {
            LoginItem()
            if model.soundMenu.status != .unavailable {
                SoundMenuItem(soundMenu: model.soundMenu)
            }
            SettingRow(title: "Let spirits out", help: "One peeks in when its speaker connects.") {
                SettingSwitch(title: "Let spirits out", isOn: Bindable(model.store).settings.letsSpiritsOut)
            }
            SettingRow(title: "Welcome") {
                Button("Play again", action: playWelcome)
                    .accessibilityLabel("Play the welcome again")
            }
        }
    }
}

/// Whether Kodama opens when you log in, as macOS has it.
struct LoginItem: View {
    @State private var status = SMAppService.mainApp.status
    @State private var failure: String?

    var body: some View {
        SettingRow(title: "Open at login", help: failure ?? (status == .requiresApproval ? "macOS needs your approval in Login Items." : nil)) {
            if status == .requiresApproval {
                Button("Open Login Items") {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } else {
                SettingSwitch(title: "Open at login", isOn: Binding(get: { status == .enabled }, set: set))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = SMAppService.mainApp.status
        }
    }

    private func set(_ isOn: Bool) {
        do {
            try isOn ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
        status = SMAppService.mainApp.status
    }
}

/// Kodama's own entry in the Sound menu, added and removed with your password.
private struct SoundMenuItem: View {
    let soundMenu: SoundMenuDriver

    var body: some View {
        SettingRow(title: "Show in the Sound menu") {
            if soundMenu.isInstalling {
                ProgressView()
                    .controlSize(.small)
            }
            if soundMenu.status == .outdated {
                Button("Update", action: soundMenu.install)
                    .accessibilityLabel("Update Kodama in the Sound menu")
            }
            SettingSwitch(title: "Show in the Sound menu", isOn: Binding(get: { soundMenu.status != .notInstalled }, set: { isOn in
                isOn ? soundMenu.install() : soundMenu.remove()
            }))
        }
        .disabled(soundMenu.isInstalling)
    }
}

private struct MenuBarIconChoice: View {
    let title: String
    let redRope: Bool
    let model: KodamaModel

    var body: some View {
        let isSelected = model.store.settings.showsRope == redRope
        Button {
            model.store.settings.showsRope = redRope
        } label: {
            VStack(spacing: 8) {
                sample
                    .frame(maxWidth: .infinity)
                    .frame(height: 78)
                    .background { ClearingBackdrop() }
                    .clipShape(.rect(cornerRadius: 14))
                    .environment(\.colorScheme, .dark)
                    .overlay(RoundedRectangle(cornerRadius: 19).strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2.5).padding(-5))
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) menu bar icon")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var sample: some View {
        HStack(spacing: 13) {
            Image(systemName: "wifi")
            Image("kodama", bundle: #bundle)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, redRope ? Color(nsColor: MenuBarIcon.ropeColor) : .white)
                .font(.system(size: 18))
            Image(systemName: "battery.75percent")
        }
        .font(.system(size: 14))
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .frame(height: 34)
        .glassEffect(.regular, in: .capsule)
        .accessibilityHidden(true)
    }
}

// MARK: - Speakers

private struct SpeakersPane: View {
    let model: KodamaModel
    let dress: (KnownSpeaker) -> Void

    /// The one you pointed at last, in the forest or in the list. It stays lit between two
    /// rows, where the pointer is on neither.
    @State private var pointedAt: String?
    @Environment(\.openURL) private var openURL

    var body: some View {
        let known = model.knownSpeakers
        let lit = (known.first { $0.id == pointedAt } ?? known.first)?.id
        SpeakerGathering(model: model, lit: lit) { pointedAt = $0 }
        if !known.isEmpty {
            SettingCard {
                ForEach(known) { speaker in
                    row(speaker, isLit: speaker.id == lit)
                }
            }
        }
        SettingCard {
            SettingRow(title: "Show AirPlay speakers", help: musicHelp) {
                if model.music.isDenied {
                    Button("Open") {
                        openURL(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                    }
                    .accessibilityLabel("Open Privacy & Security")
                }
                SettingSwitch(title: "Show AirPlay speakers", isOn: Binding(
                    get: { model.music.isOn },
                    set: { model.music.setOn($0) }))
            }
            SettingRow(title: "Use the microphone to stay in sync") {
                SettingSwitch(title: "Use the microphone to stay in sync", isOn: Binding(
                    get: { model.store.settings.listensForSync },
                    set: { model.store.settings.listensForSync = $0 }))
            }
        }
        .task { await model.music.look() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.music.look() }
        }
    }

    /// Opens the speaker's page. Only the one whose spirit is in the light says so.
    private func row(_ speaker: KnownSpeaker, isLit: Bool) -> some View {
        Button {
            pointedAt = speaker.id
            dress(speaker)
        } label: {
            HStack(spacing: 8) {
                SpeakerSymbol(symbol: speaker.symbol, isActive: false)
                Text(speaker.name)
                    .foregroundStyle(speaker.isAway ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let note = note(on: speaker) {
                    Text(note)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                Spacer(minLength: 0)
                if isLit {
                    Text("Customize")
                        .fixedSize()
                        .padding(.horizontal, 11)
                        .frame(height: 24)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 41)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside {
                pointedAt = speaker.id
            }
        }
        .accessibilityLabel("Customize \(speaker.name)")
        .accessibilityValue(speaker.isAway ? "Not connected" : note(on: speaker) ?? "")
    }

    private func note(on speaker: KnownSpeaker) -> String? {
        switch speaker.place {
        case .here(let output) where model.devices.hiddenOutputs.contains(output): "Hidden"
        case .here(let output) where model.rooms.activeOutputs.contains(output) && !model.rooms.isWaiting(output): "Playing"
        case .music(let speaker) where speaker.isSelected && model.music.isPlaying: "Playing"
        default: nil
        }
    }

    private var musicHelp: String {
        if model.music.isDenied {
            "Let Kodama control Music in Privacy & Security."
        } else if model.music.isWaitingForMusic {
            "Open Music to see them."
        } else {
            "They play what\u{2019}s on in Apple Music."
        }
    }
}

// MARK: - About

private struct AboutPane: View {
    let updates: any Updates

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 10) {
            ShySpirit()
            Text("Kodama")
                .font(.system(size: 22, weight: .bold))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .padding(.bottom, 8)
        SettingCard {
            SettingRow(title: "Version") {
                SettingValue(text: appVersion)
                    .textSelection(.enabled)
            }
            .accessibilityElement(children: .combine)
            SettingRow(title: "What's new") {
                Button("Show \u{2197}") {
                    openURL(URL(string: "https://github.com/felitrejos/kodama/releases")!)
                }
                .accessibilityLabel("Show what's new")
            }
        }
        SettingCard {
            SettingRow(title: "Updates") {
                Button("Check now", action: updates.check)
                    .disabled(!updates.canCheck)
                    .accessibilityLabel("Check for updates now")
            }
            SettingRow(title: "Check automatically") {
                SettingSwitch(title: "Check for updates automatically", isOn: Binding(get: { updates.checksAutomatically }, set: { updates.checksAutomatically = $0 }))
            }
        }
    }
}

/// The app icon, alive. Poke it too often and it turns its back on you for a while.
private struct ShySpirit: View {
    private static let side: CGFloat = 104
    private static let patience = 5

    @State private var pokes = 0
    @State private var isSulking = false
    @State private var pointer: CGPoint?

    var body: some View {
        let shape = SpiritShape.bookshelf
        let tile = RoundedRectangle(cornerRadius: 24, style: .continuous)
        ZStack(alignment: .bottom) {
            tile.fill(LinearGradient(colors: [Color(red: 0.24, green: 0.30, blue: 0.26), Color(red: 0.08, green: 0.11, blue: 0.09)], startPoint: .top, endPoint: .bottom))
            LivingSpirit(shape: shape, unit: 22, target: pointer.map { CGPoint(x: $0.x - Self.side / 2, y: $0.y - 44) }, showsBack: isSulking, knocks: pokes)
                .padding(.bottom, 12)
        }
        .frame(width: Self.side, height: Self.side)
        .clipShape(tile)
        .overlay(tile.strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
        .onContinuousHover { phase in
            if case .active(let location) = phase {
                pointer = location
            } else {
                pointer = nil
            }
        }
        .onTapGesture {
            guard !isSulking else {
                return
            }
            Trackpad.tap()
            pokes += 1
            isSulking = pokes.isMultiple(of: Self.patience)
        }
        .task(id: isSulking) {
            guard isSulking else {
                return
            }
            try? await Task.sleep(for: .seconds(5))
            isSulking = false
        }
        .accessibilityHidden(true)
    }
}
