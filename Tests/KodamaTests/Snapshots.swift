import AppKit
import KodamaCore
import Sprue
import SwiftUI
import Testing

/// Pictures of the panel, Settings, the update window and the opening for a person to look at,
/// written to the folder in `SNAPSHOTS` (`TEST_RUNNER_SNAPSHOTS` through xcodebuild). Nothing
/// is compared. `readme-*` are the README's, over the wallpaper in `WALLPAPER`.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SNAPSHOTS"] != nil))
struct Snapshots {

    @Test func panel() async throws {
        for scheme in [ColorScheme.light, .dark] {
            let suffix = scheme == .light ? "light" : "dark"
            try await shot("menu-sync-\(suffix)", PreviewData.model(), scheme)
            try await shot("menu-output-\(suffix)", PreviewData.model(ticks: ["klipsch"]), scheme)
            try await shot("no-apps-\(suffix)", KodamaModel(previewOutputs: [PreviewData.speakers, PreviewData.klipsch], apps: [], settings: PreviewData.settings, defaultOutputID: PreviewData.klipsch.id, kodamaOutputStatus: .unavailable), scheme)
            try await shot("increase-contrast-\(suffix)", PreviewData.model(), scheme) { AnyView($0.environment(\._colorSchemeContrast, .increased)) }
            try await shot("highlight-\(suffix)", PreviewData.model(), scheme, keys: [.down])
            try await shot("highlight-contrast-\(suffix)", PreviewData.model(), scheme, keys: Array(repeating: .down, count: 5)) { AnyView($0.environment(\._colorSchemeContrast, .increased)) }
            try await shot("apps-\(suffix)", PreviewData.model(), scheme, keys: Array(repeating: .down, count: 6) + [.return])
            try await shot("hidden-apps-\(suffix)", PreviewData.model(hiddenApps: ["Dia"]), scheme, keys: Array(repeating: .down, count: 6) + [.return] + Array(repeating: .down, count: PreviewData.apps.count + 1) + [.return])
            var away = PreviewData.settings
            away.ticks = ["klipsch", "airpods"]
            away.speakerNames = ["airpods": PreviewData.airPods.name]
            try await shot("away-\(suffix)", KodamaModel(previewOutputs: [PreviewData.speakers, PreviewData.klipsch], apps: PreviewData.apps, settings: away, defaultOutputID: PreviewData.klipsch.id), scheme)
            away.ticks = ["airpods"]
            try await shot("away-only-\(suffix)", KodamaModel(previewOutputs: [PreviewData.speakers, PreviewData.klipsch], apps: PreviewData.apps, settings: away, defaultOutputID: PreviewData.klipsch.id), scheme)
            let held = PreviewData.model(ticks: ["speakers", "klipsch", "airpods"], kodamaOutputStatus: .installed)
            held.rooms.holdToLead(because: "These speakers couldn't start together.")
            try await shot("held-\(suffix)", held, scheme)
        }
        for scheme in [ColorScheme.light, .dark] {
            var settings = PreviewData.settings
            settings.ticks = ["speakers"]
            settings.showsMusicSpeakers = true
            let model = KodamaModel(previewOutputs: [PreviewData.speakers, PreviewData.klipsch], apps: PreviewData.apps, settings: settings, defaultOutputID: PreviewData.speakers.id, music: PreviewData.music)
            await model.music.look()
            try await shot("airplay-\(scheme == .light ? "light" : "dark")", model, scheme)
            try await shot("airplay-asleep-\(scheme == .light ? "light" : "dark")", model, scheme, keys: Array(repeating: .down, count: 4))
        }
        let speakerProblem = PreviewData.model()
        speakerProblem.problems.show("Couldn't play here.", about: .speaker(uid: PreviewData.airPods.uid))
        try await shot("problem-speaker", speakerProblem, .light)
        let microphoneProblem = PreviewData.model()
        microphoneProblem.problems.show("Kodama needs the microphone to align your speakers.", about: .align, fix: .openMicrophoneSettings)
        try await shot("problem-microphone", microphoneProblem, .light)
        try await shot("reduce-transparency", PreviewData.model(), .light) { AnyView($0.environment(\._accessibilityReduceTransparency, true)) }
        try await shot("reduce-motion", PreviewData.model(), .light) { AnyView($0.environment(\._accessibilityReduceMotion, true)) }
    }

    /// A summer's day at noon, whatever the clock says.
    private static let noon = time(month: 6, hour: 12)

    private static func time(month: Int, hour: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: month, day: 15, hour: hour))!
    }

    @Test func forest() async throws {
        for month in [6, 12] {
            for hour in [7, 12, 23] {
                try await shot("forest-\(month)-\(hour)", PreviewData.model(), .dark, time: Self.time(month: month, hour: hour))
            }
        }
    }

    @Test func settings() async throws {
        for scheme in [ColorScheme.light, .dark] {
            for pane in SettingsPane.allCases {
                let model = PreviewData.model(kodamaOutputStatus: .installed, hiddenApps: ["Dia"])
                model.store.settings.speakerNames["den"] = "Den Speaker"
                let view = SettingsView(model: model, updates: NoUpdates(), playWelcome: {}, pane: pane).environment(\.appearsActive, true).environment(\.forestTime, Self.noon)
                let window = GlassWindow(size: SettingsView.size, content: view)
                window.appearance = NSAppearance(named: scheme == .light ? .aqua : .darkAqua)
                window.makeKeyAndOrderFront(nil)
                try await Task.sleep(for: .milliseconds(700))
                try capture(window, as: "settings-\(pane.id)-\(scheme == .light ? "light" : "dark")")
                window.close()
            }
        }
    }

    @Test func dressing() async throws {
        let model = PreviewData.model(kodamaOutputStatus: .installed)
        model.store.settings.looks = [
            "klipsch": Look(name: "Living Room", wood: .walnut, rope: .gold, hat: .acorn),
            "speakers": Look(wood: .cherry, rope: .indigo, hat: .blossom), "airpods": Look(wood: .birch, rope: .moss, hat: .sprout),
            "display": Look(wood: .drift, rope: .straw, hat: .snow),
        ]
        var settings = PreviewData.settings
        settings.showsMusicSpeakers = true
        for (name, remote) in [("open", PreviewData.music), ("closed", .closed)] as [(String, MusicRemote)] {
            let model = KodamaModel(previewOutputs: [PreviewData.speakers, PreviewData.klipsch], apps: [], settings: settings, defaultOutputID: PreviewData.speakers.id, music: remote)
            await model.music.look()
            let view = SettingsView(model: model, updates: NoUpdates(), playWelcome: {}, pane: .speakers).environment(\.appearsActive, true).environment(\.forestTime, Self.noon)
            let window = GlassWindow(size: SettingsView.size, content: view)
            window.appearance = NSAppearance(named: .darkAqua)
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(700))
            try capture(window, as: "music-\(name)")
            window.close()
        }
        // More of them than fit.
        model.store.settings.appRoutes = Dictionary(uniqueKeysWithValues: (1...7).map { ("app \($0)", "away \($0)") })
        for index in 1...7 {
            model.store.settings.speakerNames["away \(index)"] = "The Speaker With a Very Long Name in Room \(index)"
        }
        for (name, id) in [("closed", nil), ("klipsch", "klipsch"), ("speakers", "speakers"), ("airpods", "airpods"), ("away", "away 1")] as [(String, String?)] {
            for scheme in [ColorScheme.light, .dark] {
                let view = SettingsView(model: model, updates: NoUpdates(), playWelcome: {}, pane: .speakers, dressed: id).environment(\.appearsActive, true).environment(\.forestTime, Self.noon)
                let window = GlassWindow(size: SettingsView.size, content: view)
                window.appearance = NSAppearance(named: scheme == .light ? .aqua : .darkAqua)
                window.makeKeyAndOrderFront(nil)
                try await Task.sleep(for: .milliseconds(700))
                try capture(window, as: "dressing-\(name)-\(scheme == .light ? "light" : "dark")")
                window.close()
            }
        }
        for scheme in [ColorScheme.light, .dark] {
            try await shot("dressed-\(scheme == .light ? "light" : "dark")", model, scheme)
        }
    }

    @Test func swipingBack() async throws {
        let model = PreviewData.model()
        model.store.settings.looks = ["klipsch": Look(name: "Living Room", wood: .walnut, rope: .gold, hat: .acorn)]
        let window = GlassWindow(size: SettingsView.size, content: SettingsView(model: model, updates: NoUpdates(), playWelcome: {}, pane: .speakers, dressed: "klipsch").environment(\.appearsActive, true).environment(\.forestTime, Self.noon))
        window.appearance = NSAppearance(named: .darkAqua)
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(600))
        window.scroll(.began, x: 10)
        for step in 1...6 {
            window.scroll(.changed, x: 45)
            try await Task.sleep(for: .milliseconds(60))
            if step.isMultiple(of: 2) {
                try capture(window, as: "swipe-\(step / 2)")
            }
        }
        window.scroll(.ended, x: 0)
        try await Task.sleep(for: .milliseconds(160))
        try capture(window, as: "swipe-4")
        try await Task.sleep(for: .milliseconds(600))
        try capture(window, as: "swipe-5")
    }

    @Test func playing() async throws {
        let play = Playground()
        let window = GlassWindow(size: CGSize(width: 363, height: 168), content: SpeakerGathering(model: PreviewData.model(), lit: nil, light: { _ in }, play: play).environment(\.appearsActive, true).environment(\.forestTime, Self.noon))
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(600))
        func film(_ name: String, frames: Int, every milliseconds: Int) async throws {
            for frame in 0..<frames {
                try draw(window, as: "\(name)-\(frame)")
                try await Task.sleep(for: .milliseconds(milliseconds))
            }
        }
        let id = PreviewData.klipsch.uid
        for trick in Puppet.Trick.allCases {
            play.poke(id, room: 2)
            try await film("playing-\(trick)", frames: 8, every: 45)
            try await Task.sleep(for: .milliseconds(900))
        }
        play.pickUp(id, at: CGPoint(x: 0.3, y: 2.6))
        for step in 1...24 {
            let part = Double(step) / 24
            play.carry(to: CGPoint(x: 0.3 + 8 * part, y: 2.6 + 3 * sin(part * .pi / 1.6)), room: 3)
            try await Task.sleep(for: .milliseconds(16))
            if step.isMultiple(of: 3) {
                try draw(window, as: "playing-drag-\(step / 3 - 1)")
            }
        }
        play.letGo(falls: true)
        try await film("playing-drop", frames: 24, every: 60)
        for _ in 0..<50 where play.isMoving {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(!play.isMoving, "\(play[id])")
    }

    @Test func update() async throws {
        let steps: [(String, UpdateStep)] = [
            ("found", .found(version: "1.1.0", notes: ["Every speaker is a wooden spirit in a clearing at the top of the panel.", "Kodama remembers each setup, and how loud it was.", "App volumes moved behind Apps in the panel."]) { _ in }),
            ("updating", .updating {}),
            ("current", .message(title: "Kodama is up to date", detail: "You have 1.0.0, the newest version.") {}),
        ]
        for (name, step) in steps {
            let status = UpdateStatus(step: step)
            status.progress = 0.62
            let window = GlassWindow(size: step.size, controls: [], content: SoftwareUpdate(status: status).environment(\.appearsActive, true).environment(\.forestTime, Self.noon))
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(700))
            try capture(window, as: "update-\(name)")
            window.close()
        }
    }

    @Test func opening() async throws {
        let outputs = [PreviewData.speakers, PreviewData.klipsch, PreviewData.display, PreviewData.airPodsMax, PreviewData.airPods]
        let sound = QuietSound()
        let opening = Opening(outputs: outputs, sound: sound)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = NSHostingView(rootView: OpeningView(opening: opening, icon: CGRect(x: 1000, y: 4, width: 18, height: 18)) { false })
        window.orderFrontRegardless()
        func play(_ seconds: Double, then name: String) async throws {
            for _ in 0..<Int(seconds * 60) {
                opening.advance(by: 1 / 60)
            }
            try await Task.sleep(for: .milliseconds(600))
            try draw(window, as: "opening-\(name)")
        }
        let layout = StageLayout(size: window.frame.size, reach: opening.reach)
        opening.begin(ceiling: layout.ceiling, brim: 33 / layout.unit)
        try await play(1.3, then: "0-a-peek")
        try await play(0.7, then: "0-b-other-way")
        try await play(1.9, then: "0-c-leaning")
        try await play(0.55, then: "0-d-falling")
        try await play(0.4, then: "0-e-landed")
        try await play(0.12, then: "0-f-mist")
        try await play(0.25, then: "0-g-forest")
        try await play(1.6, then: "1-alone")
        opening.knock(on: "speakers")
        try await play(1.5, then: "2-coming")
        try await play(3, then: "3-gathered")
        opening.knock(on: "speakers")
        try await play(0.4, then: "4-echo")
        try await play(2, then: "5-echoed")
        opening.lineUp()
        try await Task.sleep(for: .milliseconds(100))
        try await play(0.5, then: "6-lined-up")
        opening.knock(on: "klipsch")
        try await play(0.1, then: "7-unison")
        try await play(2.4, then: "8-warm")
        try await play(1.35, then: "9-leaving")
        try await play(0.5, then: "10-flying")
        window.close()
    }

    @Test func dancing() async throws {
        var settings = KodamaSettings()
        settings.showsMusicSpeakers = true
        settings.ticks = [PreviewData.speakers.uid, PreviewData.klipsch.uid]
        let colors = [AlbumColor(hue: 0.95, saturation: 0.6, brightness: 0.98), AlbumColor(hue: 0.52, saturation: 0.6, brightness: 0.98), AlbumColor(hue: 0.12, saturation: 0.7, brightness: 0.98)]
        let model = KodamaModel(
            previewOutputs: [PreviewData.speakers, PreviewData.klipsch], apps: PreviewData.apps, settings: settings, defaultOutputID: PreviewData.speakers.id,
            music: PreviewData.music, songs: SongRemote(ask: { $0 == .music ? "song" : nil }, colors: { _ in colors }))
        await model.music.look()
        await model.nowPlaying.look(at: [.music])
        for (name, energy) in [("lively", 0.9), ("calm", 0.1)] {
            model.beats.dance(to: Beat(period: 0.5, time: ProcessInfo.processInfo.systemUptime, energy: energy), at: .now)
            let window = Panel()
            window.setContentSize(CGSize(width: Design.menuWidth, height: Design.maxPanelHeight))
            window.contentView = NSHostingView(rootView: PanelView(height: Design.maxPanelHeight) { MenuContent(model: model).environment(\.forestTime, Self.noon) })
            window.orderFrontRegardless()
            try await Task.sleep(for: .seconds(2.5))
            for frame in 10..<34 {
                try await Task.sleep(for: .milliseconds(70))
                try capture(window, as: "dancing-\(name)-\(frame)")
            }
            window.close()
        }
    }

    /// The panel open on a desktop, at its speakers and at its apps.
    @Test func readme() async throws {
        let wallpaper = try #require(ProcessInfo.processInfo.environment["WALLPAPER"].flatMap(NSImage.init(contentsOfFile:)))
        var settings = PreviewData.settings
        settings.showsMusicSpeakers = true
        settings.looks = ["klipsch": Look(name: "Living Room", wood: .walnut, rope: .gold), "airpods": Look(wood: .birch, rope: .moss, hat: .sprout)]
        let colors = [AlbumColor(hue: 0.95, saturation: 0.6, brightness: 0.98), AlbumColor(hue: 0.52, saturation: 0.6, brightness: 0.98), AlbumColor(hue: 0.12, saturation: 0.7, brightness: 0.98)]
        let model = KodamaModel(
            previewOutputs: [PreviewData.speakers, PreviewData.klipsch, PreviewData.airPods], apps: PreviewData.apps, settings: settings, defaultOutputID: PreviewData.speakers.id,
            music: PreviewData.music, songs: SongRemote(ask: { $0 == .music ? "song" : nil }, colors: { _ in colors }))
        model.rooms.startUp()
        await model.music.look()
        await model.nowPlaying.look(at: [.music])
        model.beats.dance(to: Beat(period: 0.5, time: ProcessInfo.processInfo.systemUptime, energy: 0.9), at: .now)
        let window = Panel()
        window.setContentSize(CGSize(width: 560, height: 430))
        window.contentView = NSHostingView(rootView: Desktop(wallpaper: wallpaper) { MenuContent(model: model).environment(\.forestTime, Self.noon) })
        window.orderFrontRegardless()
        window.makeKey()
        defer { window.close() }
        try await Task.sleep(for: .seconds(2.5))
        for frame in 10..<26 {
            try await Task.sleep(for: .milliseconds(90))
            try capture(window, as: "readme-speakers-\(frame)")
        }
        for _ in 0..<12 {
            try window.press(.down)
        }
        try window.press(.return)
        try await Task.sleep(for: .milliseconds(900))
        try capture(window, as: "readme-apps")
    }

    private struct Desktop<Content: View>: View {
        let wallpaper: NSImage
        @ViewBuilder let content: Content

        var body: some View {
            VStack(alignment: .leading, spacing: Design.tileSpacing) {
                HStack(spacing: 20) {
                    Image("kodama", bundle: #bundle)
                        .font(.system(size: 14.5))
                        .imageScale(.large)
                        .frame(width: 34, height: 24)
                        .background(.white.opacity(0.22), in: .capsule)
                    Spacer()
                    Image(systemName: "battery.75percent")
                    Image(systemName: "wifi")
                    Image(systemName: "switch.2")
                    Text("Sat 26 Dec  9:41")
                }
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
                .padding(.trailing, 6)
                .frame(height: 33)
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
            }
            .frame(width: Design.menuWidth)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.trailing, 14)
            .background {
                Image(nsImage: wallpaper).resizable().scaledToFill()
            }
            .clipped()
            .environment(\.colorScheme, .dark)
        }
    }

    @Test func arrival() async throws {
        let model = KodamaModel(previewOutputs: [PreviewData.speakers, PreviewData.klipsch, PreviewData.airPods], apps: [], settings: KodamaSettings(), defaultOutputID: PreviewData.speakers.id)
        model.devices.hide(PreviewData.klipsch)
        model.setMenuOpen(true)
        model.setMenuOpen(false)
        model.devices.show(PreviewData.klipsch)
        let window = Panel()
        window.setContentSize(CGSize(width: Design.menuWidth, height: Design.maxPanelHeight))
        window.contentView = NSHostingView(rootView: PanelView(height: Design.maxPanelHeight) { MenuContent(model: model).environment(\.forestTime, Self.noon) })
        window.orderFrontRegardless()
        for frame in 10..<34 {
            try await Task.sleep(for: .milliseconds(70))
            try capture(window, as: "arrival-\(frame)")
        }
        window.close()
    }

    @Test func walkthrough() async throws {
        for page in Walkthrough.Page.allCases {
            let card = GlassWindow(size: page.size, controls: .closable, content: Walkthrough(page: page, next: {}, openSettings: {}).environment(\.appearsActive, true))
            card.orderFrontRegardless()
            let tour = Tour()
            let panel = Panel()
            panel.setFrame(NSRect(x: 0, y: 0, width: Design.menuWidth + 2 * Panel.margin, height: 440), display: true)
            panel.contentView = NSHostingView(rootView: TourPanelView(tour: tour, height: 392))
            panel.orderFrontRegardless()
            tour.play(page.scene)
            try await Task.sleep(for: .milliseconds(700))
            try capture(card, as: "walkthrough-\(page.rawValue)-card")
            for moment in 0..<(page.scene == nil ? 1 : 12) {
                try await Task.sleep(for: .milliseconds(450))
                panel.childWindows?.forEach { $0.orderOut(nil) }
                try capture(panel, as: "walkthrough-\(page.rawValue)-\(moment + 10)")
            }
            tour.stop()
            panel.close()
            card.close()
        }
    }

    final class NoUpdates: Updates {
        var checksAutomatically = true
        let canCheck = true
        func check() {}
    }

    private func shot(_ name: String, _ model: KodamaModel, _ scheme: ColorScheme, keys: [Key] = [], time: Date = noon, environment: (AnyView) -> AnyView = { $0 }) async throws {
        let root = environment(AnyView(MenuContent(model: model)))
            .frame(width: Design.menuWidth)
            .environment(\.colorScheme, scheme)
            .environment(\.forestTime, time)
            .tint(.blue)
        let host = NSHostingView(rootView: PanelView(height: Design.maxPanelHeight) { root })
        let window = Panel()
        window.setContentSize(host.fittingSize)
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        window.appearance = NSAppearance(named: scheme == .light ? .aqua : .darkAqua)
        window.contentView = host
        window.orderFrontRegardless()
        window.makeKey()
        try await Task.sleep(for: .milliseconds(900))
        window.setContentSize(host.fittingSize)
        for key in keys {
            try window.press(key)
        }
        try await Task.sleep(for: .milliseconds(300))
        // The haze needs something behind it, and would come out black.
        window.childWindows?.forEach { $0.orderOut(nil) }
        try capture(window, as: name)
        window.orderOut(nil)
    }

    /// Draws the window's view without the window server, which works on a locked Mac but
    /// leaves out what lies behind glass.
    private func draw(_ window: NSWindow, as name: String) throws {
        let folder = try #require(ProcessInfo.processInfo.environment["SNAPSHOTS"])
        let view = try #require(window.contentView)
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        try #require(image.representation(using: .png, properties: [:])).write(to: URL(filePath: "\(folder)/\(name).png"))
    }

    private func capture(_ window: NSWindow, as name: String) throws {
        let folder = try #require(ProcessInfo.processInfo.environment["SNAPSHOTS"])
        let capture = try Process.run(URL(filePath: "/usr/sbin/screencapture"), arguments: ["-o", "-x", "-l", "\(window.windowNumber)", "\(folder)/\(name).png"])
        capture.waitUntilExit()
        #expect(capture.terminationStatus == 0, "screencapture needs Screen Recording for the test runner")
    }
}
