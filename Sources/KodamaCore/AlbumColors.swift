/// A colour by its hue, saturation and brightness, each 0 to 1.
public struct AlbumColor: Equatable, Sendable {
    public let hue: Double
    public let saturation: Double
    public let brightness: Double

    public init(hue: Double, saturation: Double, brightness: Double) {
        self.hue = hue
        self.saturation = saturation
        self.brightness = brightness
    }

    init(red: Double, green: Double, blue: Double) {
        let top = max(red, green, blue), range = top - min(red, green, blue)
        let sixth = if range == 0 {
            0.0
        } else if top == red {
            (green - blue) / range
        } else if top == green {
            (blue - red) / range + 2
        } else {
            (red - green) / range + 4
        }
        self.init(hue: (sixth < 0 ? sixth + 6 : sixth) / 6, saturation: top == 0 ? 0 : range / top, brightness: top)
    }

    /// The up to three colours an album cover is remembered by, strongest first, bright enough to
    /// glow in the forest. None for one in black and white.
    /// - Parameter pixels: Red, green, blue and one unused byte for each pixel.
    public static func standingOut(in pixels: [UInt8]) -> [AlbumColor] {
        let count = 24
        var bins = [(weight: Double, offset: Double, saturation: Double)](repeating: (0, 0, 0), count: count)
        for start in stride(from: 0, to: pixels.count - 3, by: 4) {
            let color = AlbumColor(red: Double(pixels[start]) / 255, green: Double(pixels[start + 1]) / 255, blue: Double(pixels[start + 2]) / 255)
            guard color.saturation > 0.2, color.brightness > 0.15 else {
                continue
            }
            let place = color.hue * Double(count)
            let bin = Int(place.rounded()) % count
            let weight = color.saturation * color.brightness
            bins[bin].weight += weight
            bins[bin].offset += weight * (place - place.rounded())
            bins[bin].saturation += weight * color.saturation
        }
        let strongest = bins.indices.sorted { bins[$0].weight > bins[$1].weight }
        // A few stray pixels aren't what anyone remembers.
        let least = max(bins[strongest[0]].weight * 0.08, Double(pixels.count / 4) * 0.01)
        var picked: [Int] = []
        for bin in strongest where bins[bin].weight >= least && picked.count < 3 {
            let isNear = picked.contains { min(abs($0 - bin), count - abs($0 - bin)) < 3 }
            if !isNear {
                picked.append(bin)
            }
        }
        return picked.map { bin in
            let hue = (Double(bin) + bins[bin].offset / bins[bin].weight) / Double(count)
            return AlbumColor(hue: hue < 0 ? hue + 1 : hue, saturation: min(max(bins[bin].saturation / bins[bin].weight, 0.45), 0.8), brightness: 0.98)
        }
    }
}
