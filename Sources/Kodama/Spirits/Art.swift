import ImageIO
import SwiftUI

/// Kodama's pictures, read once at the size they're shown at.
@MainActor
enum Art {
    enum Light: String {
        case cool, warm
    }

    private static var pictures: [String: Image] = [:]

    static func spirit(_ shape: SpiritShape, _ light: Light, size: CGFloat) -> Image {
        picture("\(shape.rawValue)-\(light.rawValue)", "heic", size: size)
    }

    static func clearing(_ light: Light, size: CGFloat) -> Image {
        picture("clearing-\(light.rawValue)", "heic", size: size)
    }

    static let eye = picture("eye", "png", size: 72)

    /// `size` is the longest side in points. Sizes step up in halves, so a spirit that grows
    /// a little keeps its picture.
    private static func picture(_ name: String, _ type: String, size: CGFloat) -> Image {
        let pixels = pow(2, (log2(Double(size) * 2) * 2).rounded(.up) / 2).rounded()
        let key = "\(name) \(pixels)"
        if let picture = pictures[key] {
            return picture
        }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ] as CFDictionary
        guard let url = #bundle.url(forResource: name, withExtension: type),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
        else {
            preconditionFailure("\(name).\(type) is missing from the app")
        }
        let picture = Image(decorative: image, scale: 2)
        pictures[key] = picture
        return picture
    }
}
