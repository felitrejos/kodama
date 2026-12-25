import SwiftUI

/// The body a speaker's spirit has, and where its parts sit in its picture. Lengths are in
/// the units the spirits were modelled in, so they keep their sizes next to each other.
enum SpiritShape: String, CaseIterable {
    case laptop, tower, bookshelf, display, headphones, buds

    /// How wide its picture is; every picture is square.
    var side: Double { measurements.side }
    /// How wide the body is, rope included.
    var width: Double { measurements.width }
    var height: Double { measurements.height }
    /// Half the distance between the eyes.
    var eyeSpread: Double { measurements.eyeSpread * side }
    var eyeRadius: Double { measurements.eyeRadius * side }
    /// How round the head is where the eyes sit.
    var headRadius: Double { measurements.girth * 0.95 }
    /// Where the eyes and the middle of the base are, down the picture from 0 to 1.
    var eyeLine: Double { measurements.eyeLine }
    var ground: Double { measurements.ground }
    /// The middle of its body in a frame that ends at its foot, to tumble around.
    var middle: UnitPoint { UnitPoint(x: 0.5, y: 1 - height / (2 * ground * side)) }
    /// How far its eyes are below the top of its head.
    var crownToEyes: Double { height - (ground - eyeLine) * side }

    private struct Measurements {
        let side, width, height, girth, ground, eyeSpread, eyeLine, eyeRadius: Double
    }

    /// Printed by the script that rendered the pictures.
    private var measurements: Measurements {
        switch self {
        case .laptop: Measurements(side: 2.9575, width: 2.54, height: 2.5, girth: 1.05, ground: 0.9142, eyeSpread: 0.1171, eyeLine: 0.4851, eyeRadius: 0.0444)
        case .tower: Measurements(side: 6.2655, width: 3.45, height: 5.4, girth: 1.45, ground: 0.9222, eyeSpread: 0.0750, eyeLine: 0.3298, eyeRadius: 0.0289)
        case .bookshelf: Measurements(side: 4.1075, width: 3.0, height: 3.5, girth: 1.25, ground: 0.9175, eyeSpread: 0.0997, eyeLine: 0.4207, eyeRadius: 0.0380)
        case .display: Measurements(side: 4.125, width: 3.62, height: 3.3, girth: 1.5, ground: 0.8922, eyeSpread: 0.1200, eyeLine: 0.5194, eyeRadius: 0.0455)
        case .headphones: Measurements(side: 4.5555, width: 2.98, height: 3.9, girth: 1.25, ground: 0.9194, eyeSpread: 0.0895, eyeLine: 0.3831, eyeRadius: 0.0343)
        case .buds: Measurements(side: 2.068, width: 1.78, height: 1.75, girth: 0.72, ground: 0.9146, eyeSpread: 0.1147, eyeLine: 0.4763, eyeRadius: 0.0435)
        }
    }
}

extension SpiritShape {
    /// The body for a speaker, from its name and how it connects. One that isn't connected,
    /// whose connection Kodama doesn't keep, goes by its name.
    init(named name: String, uid: String, transport: AudioDevice.Transport? = nil) {
        self = switch AudioDevice.symbolName(named: name, transport: transport) {
        case "laptopcomputer": .laptop
        case "display": .display
        case "airpodsmax": .headphones
        case "airpods": .buds
        // Two builds, so two speakers side by side don't look the same.
        default: uid.utf8.reduce(0) { $0 &+ Int($1) }.isMultiple(of: 2) ? .bookshelf : .tower
        }
    }
}

extension AudioDevice {
    var spirit: SpiritShape {
        SpiritShape(named: name, uid: uid, transport: transport)
    }
}
