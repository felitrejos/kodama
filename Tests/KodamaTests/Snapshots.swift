import AppKit
import SwiftUI
import Testing

/// Pictures of the panel for a person to look at, written to the folder in `SNAPSHOTS`
/// (`TEST_RUNNER_SNAPSHOTS` through xcodebuild), in the default blue accent whatever this
/// Mac's is. Nothing is compared. `menu-sync-*` and
/// `menu-output-*` are the README's, in `assets/screenshots`.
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
        let speakerProblem = PreviewData.model()
        speakerProblem.problems.show("Couldn't play here.", about: .speaker(uid: PreviewData.airPods.uid))
        try await shot("problem-speaker", speakerProblem, .light)
        let microphoneProblem = PreviewData.model()
        microphoneProblem.problems.show("Kodama needs the microphone to align your speakers.", about: .align, fix: .openMicrophoneSettings)
        try await shot("problem-microphone", microphoneProblem, .light)
        try await shot("reduce-transparency", PreviewData.model(), .light) { AnyView($0.environment(\._accessibilityReduceTransparency, true)) }
        try await shot("reduce-motion", PreviewData.model(), .light) { AnyView($0.environment(\._accessibilityReduceMotion, true)) }
    }

    private func shot(_ name: String, _ model: KodamaModel, _ scheme: ColorScheme, keys: [Key] = [], environment: (AnyView) -> AnyView = { $0 }) async throws {
        let root = environment(AnyView(MenuContent(model: model)))
            .frame(width: Design.menuWidth)
            .environment(\.colorScheme, scheme)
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

    private func capture(_ window: NSWindow, as name: String) throws {
        let folder = try #require(ProcessInfo.processInfo.environment["SNAPSHOTS"])
        let capture = try Process.run(URL(filePath: "/usr/sbin/screencapture"), arguments: ["-o", "-x", "-l", "\(window.windowNumber)", "\(folder)/\(name).png"])
        capture.waitUntilExit()
        #expect(capture.terminationStatus == 0, "screencapture needs Screen Recording for the test runner")
    }
}
