import AppKit
import SwiftUI

/// Swiping back with two fingers: the page follows them, and past halfway it goes back when
/// they lift.
@MainActor
@Observable
final class Swipe {
    /// A push that carries the page a few points past its place before it settles.
    nonisolated static let settle = Animation.interpolatingSpring(stiffness: 250, damping: 25, initialVelocity: 6)

    private enum Stage {
        case passing, deciding, following, coasting
    }

    /// How far back the page is, from 0 to 1; nil unless the fingers have hold of it.
    private(set) var progress: Double?
    @ObservationIgnored private let width: CGFloat
    @ObservationIgnored private let tap: () -> Void
    @ObservationIgnored private var stage = Stage.passing
    @ObservationIgnored private var travel = CGSize.zero
    @ObservationIgnored private var held: [NSEvent] = []

    init(width: CGFloat, tap: @escaping () -> Void = Trackpad.tap) {
        self.width = width
        self.tap = tap
    }

    /// Takes a scroll, and returns the events that turned out not to be a swipe.
    func follow(_ event: NSEvent, canGoBack: Bool, goBack: () -> Void) -> [NSEvent] {
        if event.phase == .mayBegin || event.phase == .began, stage != .deciding {
            stage = canGoBack ? .deciding : .passing
            travel = .zero
        }
        let ends = event.phase == .ended || event.phase == .cancelled
        switch stage {
        case .passing:
            return [event]
        case .coasting:
            return event.momentumPhase.isEmpty ? [event] : []
        case .deciding:
            held.append(event)
            travel.width += rightward(event)
            travel.height += event.scrollingDeltaY
            guard ends || abs(travel.width) + abs(travel.height) >= 4 else {
                return []
            }
            defer { held = [] }
            guard !ends, travel.width > abs(travel.height) else {
                stage = .passing
                return held
            }
            stage = .following
            move()
        case .following where ends:
            stage = .coasting
            withAnimation(Self.settle) {
                if event.phase == .ended, let progress, progress >= 0.5 {
                    goBack()
                }
                progress = nil
            }
        case .following:
            travel.width += rightward(event)
            move()
        }
        return []
    }

    private func rightward(_ event: NSEvent) -> CGFloat {
        event.isDirectionInvertedFromDevice ? event.scrollingDeltaX : -event.scrollingDeltaX
    }

    private func move() {
        travel.width = min(max(travel.width, 0), width)
        let next = travel.width / width
        if (next >= 0.5) != ((progress ?? 0) >= 0.5) {
            tap()
        }
        progress = next
    }
}

/// Gives a window's scrolls to the page showing in it first.
@MainActor
final class SwipeInput {
    var follow: ((NSEvent) -> [NSEvent])?
}

extension EnvironmentValues {
    @Entry var swipeInput: SwipeInput?
}
