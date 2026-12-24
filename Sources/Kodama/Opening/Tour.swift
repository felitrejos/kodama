import SwiftUI

/// A sample of the panel that acts out what Kodama can do, over and over, while the card
/// beside it explains. No sound is touched.
@MainActor
@Observable
final class Tour {
    enum Scene {
        case speakers, speakerMenu, apps, appMenu
    }

    /// A right-click menu, drawn rather than real, since a real one would take the pointer.
    struct Menu: Equatable {
        let items: [String]
        let corner: CGPoint
        var chosen: String?
    }

    private static let laptop = AudioDevice(id: 1, uid: "laptop", name: "MacBook Speakers", transport: .builtIn, outputChannels: 2, inputChannels: 0)
    private static let shelf = AudioDevice(id: 2, uid: "shelf", name: "Living Room", transport: .bluetooth, outputChannels: 2, inputChannels: 0)
    private static let display = AudioDevice(id: 3, uid: "screen", name: "Studio Display", transport: .display, outputChannels: 2, inputChannels: 0)
    private static let buds = AudioDevice(id: 4, uid: "buds", name: "AirPods Pro", transport: .bluetooth, outputChannels: 2, inputChannels: 1)
    private static let music = PreviewData.app("Music", at: "/System/Applications/Music.app", processes: [101], playing: true)
    private static let call = PreviewData.app("FaceTime", at: "/System/Applications/FaceTime.app", processes: [102], playing: true)
    private static let browser = PreviewData.app("Safari", at: "/System/Cryptexes/App/System/Applications/Safari.app", processes: [103], playing: false)

    let model: KodamaModel
    private(set) var showsApps = false
    private(set) var highlight: String?
    /// Where the arrow's tip is, in the panel.
    private(set) var pointer: CGPoint?
    private(set) var isPressing = false
    private(set) var menus: [Menu] = []
    /// Where the things in the panel are, by the ID they're highlighted with.
    @ObservationIgnored var frames: [String: CGRect] = [:]
    @ObservationIgnored private var show: Task<Void, Never>?

    init() {
        var settings = KodamaSettings()
        settings.ticks = [Self.laptop.uid, Self.shelf.uid]
        settings.appVolumes = [Self.music.id: 0.8]
        settings.alignments = [[Self.laptop, Self.shelf], [Self.laptop, Self.shelf, Self.buds]].map { speakers in
            var aligned = SpeakerSet(speakers: Set(speakers.map(\.uid)))
            aligned.listenedLeadUID = Self.shelf.uid
            return aligned
        }
        model = KodamaModel(previewOutputs: [Self.laptop, Self.shelf, Self.display, Self.buds], apps: [Self.music, Self.call, Self.browser], settings: settings, defaultOutputID: Self.laptop.id)
        model.rooms.startUp()
    }

    func play(_ scene: Scene?) {
        show?.cancel()
        reset()
        guard let scene else {
            return
        }
        showsApps = scene == .appMenu
        show = Task { [weak self] in
            await self?.pause(0.9)
            while let self, !Task.isCancelled {
                switch scene {
                case .speakers: await wake()
                case .speakerMenu: await hide()
                case .apps: await turnDown()
                case .appMenu: await send()
                }
                await pause(1.4)
            }
        }
    }

    func stop() {
        show?.cancel()
    }

    private func reset() {
        pointer = nil
        highlight = nil
        isPressing = false
        menus = []
        showsApps = false
        model.rooms.show(Self.display)
        if model.rooms.isTicked(Self.buds) {
            model.rooms.toggle(Self.buds)
        }
        model.rooms.setVolume(0.6, for: Self.shelf)
        model.mixer.setRoute(nil, for: Self.call)
        model.mixer.setSliderValue(0.8, for: Self.music, gestureStart: 0.8)
    }

    // MARK: - The scenes

    /// Wakes a spirit, turns another speaker down and up, and sends the first back to sleep.
    private func wake() async {
        await click(SpeakerRow.id(Self.buds), at: Self.spirit(Self.buds)) { $0.model.rooms.toggle(Self.buds) }
        await pause(1.3)
        for level in [0.25, 0.6] {
            await drag(SpeakerRow.id(Self.shelf) + " volume", from: Double(model.rooms.volume(for: Self.shelf) ?? 0), to: level) { $0.model.rooms.setVolume(Float($1), for: Self.shelf) }
            await pause(0.5)
        }
        await click(SpeakerRow.id(Self.buds), at: Self.spirit(Self.buds)) { $0.model.rooms.toggle(Self.buds) }
    }

    private func hide() async {
        await open(SpeakerRow.id(Self.display), at: Self.spirit(Self.display), items: ["Play Only Here", "Details…", "Hide from Kodama"])
        await choose("Hide from Kodama") { $0.model.rooms.hide(Self.display) }
        await pause(1.6)
        act { $0.model.rooms.show(Self.display) }
    }

    private func turnDown() async {
        await click(MenuContent.appsID) { $0.showsApps = true }
        await pause(0.8)
        for level in [0.3, 0.8] {
            await drag(AppRow.id(Self.music) + " volume", from: model.mixer.sliderValue(for: Self.music), to: level) { $0.model.mixer.setSliderValue($1, for: Self.music, gestureStart: $1) }
            await pause(0.6)
        }
        await click(MenuContent.backID) { $0.showsApps = false }
    }

    private func send() async {
        await open(AppRow.id(Self.call), items: ["Play Through", "Hide App"])
        await point(to: "Play Through")
        act { tour in
            if let menu = tour.menus.last {
                tour.menus.append(Menu(items: ["Same as Mac"] + tour.model.devices.listedOutputs.map(\.name), corner: CGPoint(x: menu.corner.x + TourMenu.width - 6, y: menu.corner.y)))
            }
        }
        await pause(0.4)
        await choose(Self.buds.name) { $0.model.mixer.setRoute(Self.buds, for: Self.call) }
        await pause(2.2)
        act { $0.model.mixer.setRoute(nil, for: Self.call) }
    }

    // MARK: - The hand

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// Nothing changes once the scene is over, though its waits end early.
    private func act(_ change: (Tour) -> Void) {
        if !Task.isCancelled {
            withAnimation(Design.animation) { change(self) }
        }
    }

    /// Where a speaker's spirit is among `frames`, since its row has the ID they share.
    static func spirit(_ output: AudioDevice) -> String {
        "spirit \(output.uid)"
    }

    private func click(_ id: String, at place: String? = nil, _ change: (Tour) -> Void) async {
        await glide(to: id, at: place)
        await press()
        act(change)
    }

    private func press() async {
        act { $0.isPressing = true }
        await pause(0.12)
        act { $0.isPressing = false }
    }

    private func open(_ id: String, at place: String? = nil, items: [String]) async {
        await glide(to: id, at: place)
        await press()
        act { tour in
            if let tip = tour.pointer {
                tour.menus = [Menu(items: items, corner: CGPoint(x: min(tip.x, Design.menuWidth - TourMenu.width - 8), y: tip.y))]
            }
        }
        await pause(0.6)
    }

    /// Moves down the newest menu to one of its items.
    private func point(to item: String) async {
        guard let menu = menus.last, let index = menu.items.firstIndex(of: item) else {
            return
        }
        await glide(to: CGPoint(x: menu.corner.x + 46, y: menu.corner.y + TourMenu.inset + (Double(index) + 0.5) * TourMenu.rowHeight))
        act { tour in
            if !tour.menus.isEmpty {
                tour.menus[tour.menus.count - 1].chosen = item
            }
        }
        await pause(0.45)
    }

    private func choose(_ item: String, _ change: (Tour) -> Void) async {
        await point(to: item)
        await press()
        act { tour in
            tour.menus = []
            change(tour)
        }
    }

    /// Drags a slider's level, both ends given as shares of its width.
    private func drag(_ id: String, from start: Double, to end: Double, _ change: (Tour, Double) -> Void) async {
        guard let slider = frames[id] else {
            return
        }
        await glide(to: CGPoint(x: slider.minX + slider.width * start, y: slider.midY))
        act { $0.isPressing = true }
        await move(over: 0.7) { way in
            let level = start + (end - start) * way
            pointer?.x = slider.minX + slider.width * level
            change(self, level)
        }
        act { $0.isPressing = false }
    }

    private func glide(to id: String, at place: String?) async {
        guard let frame = frames[place ?? id] else {
            return
        }
        await glide(to: CGPoint(x: min(frame.midX, frame.minX + 36), y: frame.midY))
        act { $0.highlight = id }
    }

    private func glide(to point: CGPoint) async {
        guard !Task.isCancelled else {
            return
        }
        highlight = nil
        let start = pointer ?? CGPoint(x: Design.menuWidth * 0.6, y: 210)
        await move(over: 0.6) { way in
            pointer = CGPoint(x: start.x + (point.x - start.x) * way, y: start.y + (point.y - start.y) * way)
        }
        await pause(0.15)
    }

    /// Runs `step` every frame with how far along it is, easing in and out, or once at the end
    /// under Reduce Motion.
    private func move(over duration: Double, _ step: (Double) -> Void) async {
        let start = ContinuousClock.now
        var way = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1.0 : 0
        while !Task.isCancelled {
            step(way * way * (3 - 2 * way))
            guard way < 1 else {
                return
            }
            await pause(1 / 120)
            way = min(start.duration(to: .now) / .seconds(duration), 1)
        }
    }
}

/// The sample panel with the arrow and the menus over it.
struct TourPanelView: View {
    nonisolated static let space = "tour"

    let tour: Tour
    let height: CGFloat

    var body: some View {
        PanelView(height: height) {
            MenuContent(model: tour.model)
                .coordinateSpace(.named(Self.space))
                .overlay(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ForEach(tour.menus, id: \.items) { menu in
                            TourMenu(menu: menu)
                                .offset(x: menu.corner.x, y: menu.corner.y)
                                .transition(.opacity)
                        }
                        if let pointer = tour.pointer {
                            let arrow = NSCursor.arrow
                            Image(nsImage: arrow.image)
                                .scaleEffect(tour.isPressing ? 0.86 : 1, anchor: .topLeading)
                                .offset(x: pointer.x - arrow.hotSpot.x, y: pointer.y - arrow.hotSpot.y)
                                .transition(.opacity)
                        }
                    }
                }
        }
        .environment(tour)
        .accessibilityHidden(true)
    }
}

/// How a right-click menu looks.
struct TourMenu: View {
    static let width: CGFloat = 158
    static let inset: CGFloat = 5
    static let rowHeight: CGFloat = 24

    let menu: Tour.Menu

    var body: some View {
        VStack(spacing: 0) {
            ForEach(menu.items, id: \.self) { item in
                let isChosen = item == menu.chosen
                HStack {
                    Text(item)
                    Spacer(minLength: 0)
                    if item == "Play Through" {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                    }
                }
                .font(.system(size: 13))
                .foregroundStyle(isChosen ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .padding(.horizontal, 9)
                .frame(height: Self.rowHeight)
                .background(isChosen ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 7))
            }
        }
        .padding(Self.inset)
        .frame(width: Self.width)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.12)) }
        .shadow(color: .black.opacity(0.25), radius: 10, y: 5)
    }
}

/// Tells the tour, if there is one, where a part of the panel is.
private struct Toured: ViewModifier {
    let id: String
    @Environment(Tour.self) private var tour: Tour?

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(TourPanelView.space))
        } action: {
            tour?.frames[id] = $0
        }
    }
}

extension View {
    func toured(_ id: String) -> some View {
        modifier(Toured(id: id))
    }
}
