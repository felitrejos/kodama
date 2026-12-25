import Sprue
import SwiftUI

/// The card the opening ends on: what you can do in the panel, a page at a time, while the
/// sample panel beside it shows how.
struct Walkthrough: View {
    enum Page: Int, CaseIterable {
        case speakers, speakerMenu, apps, appMenu, settings

        var scene: Tour.Scene? {
            switch self {
            case .speakers: .speakers
            case .speakerMenu: .speakerMenu
            case .apps: .apps
            case .appMenu: .appMenu
            case .settings: nil
            }
        }

        var size: CGSize {
            CGSize(width: 440, height: self == .settings ? 268 : 208)
        }

        fileprivate var title: String {
            switch self {
            case .speakers: "Your speakers live up here"
            case .speakerMenu: "Hide the ones you don\u{2019}t use"
            case .apps: "Every app has its own volume"
            case .appMenu: "Send an app to one speaker"
            case .settings: "Open Kodama at login?"
            }
        }

        fileprivate var detail: String {
            switch self {
            case .speakers: "Click a spirit to wake it or send it to sleep.\nAll those awake play together, each at its own volume."
            case .speakerMenu: "Right-click a spirit to hide it, see its details\nor play only there."
            case .apps: "Click Apps to turn one down or mute it.\nThe rest stay as they are."
            case .appMenu: "Right-click an app and pick Play Through:\nmusic in the living room, calls in your AirPods."
            case .settings: "Right-click Kodama in the menu bar for Settings.\nWhat you hide comes back from there."
            }
        }
    }

    let page: Page
    let next: () -> Void
    let openSettings: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 5) {
                Text(page.title)
                    .font(.system(size: 22, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(page.detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(page)
            .transition(.blurReplace)
            if page == .settings {
                SettingCard {
                    LoginItem()
                }
                .padding(.top, 16)
            }
            Spacer(minLength: 0)
            HStack {
                SettingValue(text: "\(page.rawValue + 1) of \(Page.allCases.count)")
                Spacer()
                if page == .settings {
                    Button("Open Settings", action: openSettings)
                        .buttonStyle(.glass)
                }
                Button(page == .settings ? "Done" : "Continue", action: next)
                    .buttonStyle(.glassProminent)
                    .tint(Color.rope)
                    .keyboardShortcut(.defaultAction)
            }
            .buttonBorderShape(.capsule)
            .controlSize(.large)
        }
        .padding(.top, 48)
        .padding([.horizontal, .bottom], 20)
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: page)
        .navigationTitle("Welcome to Kodama")
    }
}

/// Puts the card and its sample panel under the menu bar icon, and turns the pages.
@MainActor
@Observable
final class Guide {
    private(set) var page = Walkthrough.Page.speakers
    @ObservationIgnored let tour = Tour()
    @ObservationIgnored private let panel = TourPanel()
    @ObservationIgnored private(set) var card: GlassWindow!
    /// The top right corner the card hangs from as it changes height.
    @ObservationIgnored private var corner = NSPoint.zero

    init(openSettings: @escaping () -> Void) {
        card = GlassWindow(size: page.size, controls: .closable, content: GuideCard(guide: self, openSettings: openSettings).environment(\.appearsActive, true))
        card.isMovable = false
        panel.level = .normal
        panel.hidesOnDeactivate = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    }

    func open(below icon: NSRect, on screen: NSScreen) {
        let height = min(Design.maxPanelHeight, screen.visibleFrame.height * Design.maxPanelScreenShare)
        panel.setFrame(Panel.frame(below: icon, height: height, in: screen.visibleFrame), display: true)
        let host = NSHostingView(rootView: TourPanelView(tour: tour, height: height))
        host.sizingOptions = []
        panel.contentView = host
        panel.alphaValue = 0
        panel.orderFront(nil)
        let glass = panel.frame.insetBy(dx: Panel.margin, dy: Panel.margin)
        corner = NSPoint(x: max(glass.minX - 16, screen.visibleFrame.minX + 16 + page.size.width), y: glass.maxY)
        placeCard()
        NSAnimationContext.animate(.easeOut(duration: 0.25)) {
            panel.fade(to: 1)
        }
        tour.play(page.scene)
    }

    func next() {
        guard let page = Walkthrough.Page(rawValue: page.rawValue + 1) else {
            return card.close()
        }
        self.page = page
        placeCard()
        tour.play(page.scene)
    }

    func close() {
        tour.stop()
        NSAnimationContext.animate(.easeIn(duration: 0.15)) {
            panel.fade(to: 0)
        } completion: { [panel, card] in
            panel.orderOut(nil)
            panel.contentView = nil
            card?.contentView = nil
        }
    }

    private func placeCard() {
        card.setFrame(NSRect(x: corner.x - page.size.width, y: corner.y - page.size.height, width: page.size.width, height: page.size.height), display: true)
    }

    /// Looks like the panel but takes no clicks, and leaves with Kodama's other windows when
    /// you switch to another app.
    private final class TourPanel: Panel {
        override var canBecomeKey: Bool { false }

        @objc func _hasActiveAppearance() -> Bool { true }

        override func sendEvent(_ event: NSEvent) {}
    }
}

private struct GuideCard: View {
    let guide: Guide
    let openSettings: () -> Void

    var body: some View {
        Walkthrough(page: guide.page, next: guide.next) {
            openSettings()
            guide.next()
        }
    }
}
