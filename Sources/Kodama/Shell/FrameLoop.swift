import AppKit

/// Calls back before each frame a window's screen draws, until it's stopped.
@MainActor
final class FrameLoop {
    private let advance: (Double) -> Void
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval?

    /// - Parameter advance: Takes the seconds since the last frame.
    init(in window: NSWindow, advance: @escaping (Double) -> Void) {
        self.advance = advance
        let link = window.displayLink(target: self, selector: #selector(frame))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// The display link keeps this alive until then.
    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func frame(_ link: CADisplayLink) {
        advance(link.targetTimestamp - (lastFrame ?? link.timestamp))
        lastFrame = link.targetTimestamp
    }
}
