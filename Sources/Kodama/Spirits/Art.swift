import ImageIO
import SwiftUI

/// Kodama's pictures, read once at the size they're shown at.
@MainActor
enum Art {
    enum Light: String, CaseIterable {
        case cool, warm, morning, night, snow
        case snowMorning = "snow-morning", snowNight = "snow-night"
    }

    /// How much wider the pictures of what spirits wear are than the spirit's own.
    static let hatScale = 1.6

    /// A picture at the size it's shown at.
    nonisolated struct Picture: Hashable {
        let name: String
        private let type: String
        private let pixels: Double

        /// `size` is the longest side in points. Sizes step up in halves, so a spirit that
        /// grows a little keeps its picture.
        private init(_ name: String, type: String = "heic", size: CGFloat) {
            self.name = name
            self.type = type
            pixels = pow(2, (log2(Double(size) * 2) * 2).rounded(.up) / 2).rounded()
        }

        static func wood(_ wood: Look.Wood, of shape: SpiritShape, size: CGFloat) -> Picture {
            Picture("\(shape.rawValue)-\(wood.rawValue)", size: size)
        }

        static func rope(_ rope: Look.Rope, around shape: SpiritShape, size: CGFloat) -> Picture {
            Picture("\(shape.rawValue)-\(rope.rawValue)", size: size)
        }

        static func hat(_ hat: Look.Hat, on shape: SpiritShape, size: CGFloat) -> Picture {
            Picture("\(shape.rawValue)-\(hat.rawValue)", size: size)
        }

        /// Undressed, in the light the opening ends with.
        static func warmSpirit(_ shape: SpiritShape, size: CGFloat) -> Picture {
            Picture("\(shape.rawValue)-warm", size: size)
        }

        static func clearing(_ light: Light, size: CGFloat) -> Picture {
            Picture("clearing-\(light.rawValue)", size: size)
        }

        static let eye = Picture("eye", type: "png", size: 72)

        var url: URL? {
            #bundle.url(forResource: name, withExtension: type)
        }

        fileprivate func read() -> CGImage {
            let options = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: pixels,
            ] as CFDictionary
            guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
            else {
                preconditionFailure("\(name).\(type) is missing from the app")
            }
            return image
        }
    }

    private static var images: [Picture: Image] = [:]

    static func image(_ picture: Picture) -> Image {
        if let image = images[picture] {
            return image
        }
        let image = Image(decorative: picture.read(), scale: 2)
        images[picture] = image
        return image
    }

    /// Reads pictures that would hold up an animation if they were read as it starts.
    static func prepare(_ pictures: [Picture]) async {
        await withTaskGroup { group in
            for picture in Set(pictures) where images[picture] == nil {
                group.addTask { (picture, picture.read()) }
            }
            for await (picture, image) in group {
                images[picture] = Image(decorative: image, scale: 2)
            }
        }
    }
}
