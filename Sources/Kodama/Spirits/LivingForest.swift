import SwiftUI

/// What it's like in the forest at a time of day and year.
struct ForestWeather: Equatable {
    enum Sky {
        case morning, day, night
    }

    let sky: Sky
    let hasSnow: Bool

    init(at time: Date, calendar: Calendar = .current) {
        sky = switch calendar.component(.hour, from: time) {
        case 6..<10: .morning
        case 10..<19: .day
        default: .night
        }
        hasSnow = Calendar(identifier: .gregorian).dateComponents(in: calendar.timeZone, from: time).month == 12
    }

    var light: Art.Light {
        switch (sky, hasSnow) {
        case (.morning, false): .morning
        case (.morning, true): .snowMorning
        case (.day, false): .cool
        case (.day, true): .snow
        case (.night, false): .night
        case (.night, true): .snowNight
        }
    }
}

extension EnvironmentValues {
    /// The time the forest goes by instead of the clock, for pictures of it.
    @Entry var forestTime: Date?
}

/// The clearing as it is right now, with fireflies on a warm night and snow in December.
struct LivingForest: View {
    @Environment(\.forestTime) private var forestTime
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.everyMinute) { context in
            let weather = ForestWeather(at: forestTime ?? context.date)
            ClearingBackdrop(light: weather.light)
                .overlay {
                    if weather.hasSnow {
                        drifting(perSecond: 30, Snowfall.draw)
                    } else if weather.sky == .night {
                        drifting(perSecond: 20, Fireflies.draw)
                    }
                }
                .clipped()
        }
    }

    private func drifting(perSecond rate: Double, _ draw: @escaping (inout GraphicsContext, CGSize, Double) -> Void) -> some View {
        TimelineView(.animation(minimumInterval: 1 / rate, paused: reduceMotion || forestTime != nil)) { context in
            let time = (forestTime ?? context.date).timeIntervalSinceReferenceDate
            Canvas { canvas, size in
                draw(&canvas, size, time)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Numbers that look thrown but come out the same every time, 0 to 1.
private func chance(_ index: Int, _ kind: Int) -> Double {
    let value = sin(Double(index) * 12.9898 + Double(kind) * 78.233) * 43_758.5453
    return value - value.rounded(.down)
}

enum Snowfall {
    /// Points of forest for each flake.
    private static let area = 1_100.0

    static func draw(in context: inout GraphicsContext, size: CGSize, time: Double) {
        for index in 0..<Int(size.width * size.height / area) {
            let nearness = chance(index, 0)
            let radius = 0.6 + 1.1 * nearness * nearness
            let fall = (9 + 15 * nearness) * time + chance(index, 1) * 1_000
            let height = size.height + 8
            // Each time a flake comes back it falls somewhere else.
            let round = (fall / height).rounded(.down)
            let column = chance(index, 2) + round * 0.618
            let sway = (3 + 4 * nearness) * sin(time * (0.5 + 0.5 * chance(index, 3)) + 6 * chance(index, 4))
            let x = (column - column.rounded(.down)) * size.width + sway
            let y = fall - round * height - 4
            context.fill(
                Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)),
                with: .color(.white.opacity(0.3 + 0.5 * nearness)))
        }
    }
}

enum Fireflies {
    /// Points of forest for each firefly.
    private static let area = 5_500.0
    private static let glow = Color(red: 0.86, green: 0.95, blue: 0.42)

    static func draw(in context: inout GraphicsContext, size: CGSize, time: Double) {
        context.blendMode = .plusLighter
        for index in 0..<max(Int(size.width * size.height / area), 3) {
            // Lit for a moment, dark for longer, each at its own pace.
            let beat = sin(time * (0.7 + 0.5 * chance(index, 0)) + 2 * .pi * chance(index, 1))
            let light = pow(max(beat, 0), 1.6)
            guard light > 0.01 else {
                continue
            }
            let pace = 0.16 + 0.14 * chance(index, 2)
            let x = size.width * chance(index, 3) + 26 * sin(time * pace + 9 * chance(index, 4)) + 9 * sin(time * pace * 2.7)
            let y = size.height * (0.12 + 0.68 * chance(index, 5)) + 13 * sin(time * pace * 1.6 + 5 * chance(index, 6))
            let radius = 7 + 5 * chance(index, 7)
            context.fill(
                Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)),
                with: .radialGradient(
                    Gradient(colors: [glow.opacity(0.42 * light), glow.opacity(0.1 * light), .clear]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: radius))
            context.fill(Path(ellipseIn: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2)), with: .color(Color(red: 0.98, green: 1, blue: 0.75).opacity(light)))
        }
    }
}
