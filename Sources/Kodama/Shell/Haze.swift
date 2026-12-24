import AppKit
import SwiftUI

/// Softly blurs and shades what lies behind the panel, around its glass and between its
/// pieces, so they stand out from a busy window. Goes behind the panel's content.
struct Haze: NSViewRepresentable {
    func makeNSView(context: Context) -> HazeAnchor {
        HazeAnchor()
    }

    func updateNSView(_ anchor: HazeAnchor, context: Context) {}
}

/// Keeps the haze in a window of its own under the panel's, since the blur reaches further
/// than the panel does and would otherwise blur the glass too.
final class HazeAnchor: NSView {
    private let haze = HazeView()
    private let float: NSPanel = {
        let float = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        float.isOpaque = false
        float.backgroundColor = .clear
        float.hasShadow = false
        float.ignoresMouseEvents = true
        float.isReleasedWhenClosed = false
        return float
    }()

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else {
            float.parent?.removeChildWindow(float)
            float.orderOut(nil)
            float.contentView = nil
            return
        }
        float.alphaValue = window.alphaValue
        float.level = window.level
        float.collectionBehavior = window.collectionBehavior
        float.contentView = haze
        let reach = Panel.margin - HazeView.reach
        float.setFrame(window.frame.insetBy(dx: reach, dy: reach), display: false)
        window.addChildWindow(float, ordered: .below)
    }

    override func layout() {
        super.layout()
        haze.size = bounds.size
    }
}

final class HazeView: NSView {
    /// How far the window reaches past the panel's content on every side.
    static let reach: CGFloat = 170
    private static let bleed: CGFloat = 60
    private static let step: CGFloat = 4

    // AppKit has no public blur that fades out at its edges. Without these, only the shade shows.
    private let blur = (NSClassFromString("CABackdropLayer") as? CALayer.Type)?.init()
    private let shade = CALayer()

    /// The size of the panel's content.
    var size = CGSize.zero {
        didSet {
            if size != oldValue {
                needsLayout = true
            }
        }
    }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        blur?.setValue(true, forKey: "windowServerAware")
        shade.shadowOpacity = 0.098
        shade.shadowRadius = 50
        shade.shadowOffset = .zero
        for sublayer in [blur, shade].compactMap(\.self) {
            layer?.addSublayer(sublayer)
        }
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        let area = CGRect(origin: CGPoint(x: Self.reach, y: Self.reach), size: size)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shade.shadowPath = CGPath(rect: area.insetBy(dx: -45, dy: -45), transform: nil)
        blur?.frame = area.insetBy(dx: -Self.bleed, dy: -Self.bleed)
        blur?.filters = filter().map { [$0] }
        CATransaction.commit()
    }

    private func filter() -> NSObject? {
        let make = NSSelectorFromString("filterWithType:")
        guard let type = NSClassFromString("CAFilter") as? NSObject.Type, type.responds(to: make),
            let filter = type.perform(make, with: "variableBlur")?.takeUnretainedValue() as? NSObject,
            let mask = mask()
        else {
            return nil
        }
        filter.setValue(1.25, forKey: "inputRadius")
        filter.setValue(mask, forKey: "inputMaskImage")
        filter.setValue(true, forKey: "inputNormalizeEdges")
        return filter
    }

    /// Full strength behind the content, fading out around it and staying off the menu bar.
    private func mask() -> CGImage? {
        let across = Self.ramp(length: size.width, before: 6)
        let down = Self.ramp(length: size.height, before: -40)
        var pixels = [UInt8](repeating: 0, count: across.count * down.count * 4)
        for (y, row) in down.enumerated() {
            for (x, column) in across.enumerated() {
                pixels[(y * across.count + x) * 4 + 3] = UInt8((row * column * 255).rounded())
            }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData) else {
            return nil
        }
        return CGImage(
            width: across.count, height: down.count, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: across.count * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alpha: .premultipliedLast), provider: data,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private static func ramp(length: CGFloat, before: CGFloat) -> [Double] {
        let softness = 18 * 2.0.squareRoot()
        return stride(from: step / 2 - bleed, to: length + bleed, by: step).map {
            max(0, erf(($0 + before) / softness) - erf(($0 - length - 6) / softness)) / 2
        }
    }
}
