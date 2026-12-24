import ServiceManagement
import SwiftUI

/// The sections of Settings.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general = "General"
    case speakers = "Speakers"
    case apps = "Apps"
    case about = "About"

    var id: Self { self }

    var tile: SymbolTile {
        switch self {
        case .general: SymbolTile(symbol: "gearshape.fill", colors: SymbolTile.stone)
        case .speakers: SymbolTile(symbol: "hifispeaker.fill", colors: [Color(red: 0.98, green: 0.50, blue: 0.36), Color(red: 0.88, green: 0.24, blue: 0.13)])
        case .apps: SymbolTile(symbol: "square.grid.2x2.fill", colors: [Color(red: 0.90, green: 0.74, blue: 0.52), Color(red: 0.73, green: 0.53, blue: 0.31)])
        case .about: SymbolTile(symbol: "info.circle.fill", colors: SymbolTile.stone)
        }
    }
}

struct SettingsView: View {
    static let size = CGSize(width: 620, height: 560)
    private static let top: CGFloat = 53

    let model: KodamaModel
    let updates: any Updates
    let playWelcome: () -> Void
    @State var pane = SettingsPane.general

    @Environment(\.appearsActive) private var isActive
    @FocusState private var isSidebarFocused: Bool
    @State private var tabbedToSidebar = false

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .padding(.top, Self.top)
                .frame(width: 224)
                .frame(maxHeight: .infinity, alignment: .top)
            SettingsColor.divider
                .frame(width: 1)
            page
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
                pane = SettingsPane.allCases[next]
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings sections")
    }

    private func item(_ pane: SettingsPane) -> some View {
        let isSelected = pane == self.pane
        let shape = RoundedRectangle(cornerRadius: 11)
        return Button {
            self.pane = pane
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

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch pane {
                case .general: GeneralPane(model: model, playWelcome: playWelcome)
                case .speakers: SpeakersPane(model: model)
                case .apps: AppsPane(model: model)
                case .about: AboutPane(updates: updates)
                }
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .font(.system(size: 13))
            .padding(.horizontal, 16)
            .padding(.top, Self.top)
            .padding(.bottom, 20)
        }
        .id(pane)
        .mask {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: 32)
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.top - 32)
                Color.black
            }
        }
        .overlay(alignment: .topLeading) {
            HStack(spacing: 6) {
                pane.tile
                Text(pane.rawValue)
                    .font(.system(size: 15, weight: .semibold))
                    .opacity(isActive ? 1 : 0.5)
            }
            .padding(.leading, 16)
            .padding(.top, 14)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
}

// MARK: - General

private struct GeneralPane: View {
    let model: KodamaModel
    let playWelcome: () -> Void

    var body: some View {
        SettingCard {
            LoginItem()
            if model.soundMenu.status != .unavailable {
                SoundMenuItem(soundMenu: model.soundMenu)
            }
            SettingRow(title: "Welcome") {
                Button("Play again", action: playWelcome)
                    .accessibilityLabel("Play the welcome again")
            }
        }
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

    var body: some View {
        SpeakerGathering(model: model)
        SettingCard {
            SettingRow(title: "Remember speakers for each setup") {
                SettingSwitch(title: "Remember speakers for each setup", isOn: Binding(
                    get: { model.store.settings.remembersSetups },
                    set: { model.rooms.setRemembersSetups($0) }))
            }
            SettingRow(title: "Listen to keep them in sync") {
                SettingSwitch(title: "Listen to keep them in sync", isOn: Binding(
                    get: { model.store.settings.listensForSync },
                    set: { model.store.settings.listensForSync = $0 }))
            }
        }
        SettingSection(title: "Shown in the Menu") {
            SettingCard {
                ForEach(model.devices.outputs) { output in
                    SettingRow(title: output.name) {
                        SettingSwitch(title: output.name, isOn: Binding(
                            get: { model.devices.listedOutputs.contains(output) },
                            set: { $0 ? model.rooms.show(output) : model.rooms.hide(output) }))
                    }
                }
            }
        }
    }
}

/// Every speaker Kodama knows, awake while it's connected. Knock on one and you hear it from
/// that speaker, and the others look to see who it was.
private struct SpeakerGathering: View {
    let model: KodamaModel

    @State private var pointer: CGPoint?
    @State private var knocks: [String: Int] = [:]
    @State private var knocked: String?
    @State private var player = KnockPlayer()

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
    }

    private var guests: [Guest] {
        model.devices.outputs.map { Guest(id: $0.uid, name: $0.name, shape: $0.spirit, output: $0) }
            + model.rooms.absentSpeakers.map { speaker in
                Guest(id: speaker.uid, name: speaker.name, shape: SpiritShape(named: speaker.name, uid: speaker.uid), output: nil)
            }
    }

    var body: some View {
        GeometryReader { geometry in
            let guests = Array(guests.prefix(8))
            let row = SpiritRow(guests.map(\.shape), width: geometry.size.width - 2 * Self.inset, unit: 21)
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(Array(guests.enumerated()), id: \.element.id) { index, guest in
                    let foot = CGPoint(x: Self.inset + row.centers[index], y: geometry.size.height - Self.floor)
                    let eyes = CGPoint(x: foot.x, y: foot.y - (guest.shape.ground - guest.shape.eyeLine) * guest.shape.side * row.unit)
                    let source = guests.firstIndex { $0.id == knocked }.map { CGPoint(x: Self.inset + row.centers[$0], y: eyes.y) } ?? pointer
                    LivingSpirit(
                        shape: guest.shape, unit: row.unit, isAwake: guest.output != nil,
                        target: guest.id == knocked ? nil : source.map { CGPoint(x: $0.x - eyes.x, y: $0.y - eyes.y) },
                        knocks: knocks[guest.id, default: 0])
                        .contentShape(.rect)
                        .onTapGesture { knock(guest) }
                        .help(guest.name)
                        .accessibilityElement()
                        .accessibilityLabel("\(guest.name), \(guest.output == nil ? "not connected" : "connected")")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("Plays a knock through it")
                        .accessibilityAction { knock(guest) }
                        .position(x: foot.x, y: foot.y - guest.shape.ground * guest.shape.side * row.unit / 2)
                }
            }
            .animation(Design.animation, value: guests.map(\.id))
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
                knocked = nil
            }
        }
    }

    private func knock(_ guest: Guest) {
        guard let output = guest.output else {
            return
        }
        knocks[guest.id, default: 0] += 1
        knocked = guest.id
        Trackpad.tap()
        player.play(guest.shape, on: output, gain: model.devices.kodamaGains[output.uid])
    }
}

// MARK: - Apps

private struct AppsPane: View {
    let model: KodamaModel

    private struct Item: Identifiable {
        let id: String
        let name: String
        let icon: NSImage
        /// Nil for an app you hid.
        let app: AudioApp?
    }

    private var items: [Item] {
        let shown = model.mixer.visibleApps.map { Item(id: $0.id, name: $0.name, icon: $0.icon, app: $0) }
        let hidden = model.mixer.hiddenApps.map { app in
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id)
            return Item(id: app.id, name: app.name, icon: url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .application), app: nil)
        }
        return (shown + hidden).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        let items = items
        if items.isEmpty {
            Text("Apps show up here while they play sound.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 150)
        } else {
            SettingSection(title: "Shown in the Menu") {
                SettingCard {
                    ForEach(items) { item in
                        HStack(spacing: 8) {
                            Image(nsImage: item.icon)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 24, height: 24)
                                .accessibilityHidden(true)
                            Text(item.name)
                            Spacer(minLength: 16)
                            SettingSwitch(title: item.name, isOn: Binding(get: { item.app != nil }, set: { isOn in
                                if isOn {
                                    model.mixer.show(appID: item.id)
                                } else if let app = item.app {
                                    model.mixer.hide(app)
                                }
                            }))
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 41)
                    }
                }
            }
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
                    openURL(URL(string: "https://github.com/felitrejos/kodo/releases")!)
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
