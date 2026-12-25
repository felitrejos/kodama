import SwiftUI

/// The spirits hanging in with their levels. The top of the view is the top of the screen.
struct ChorusView: View {
    let chorus: Chorus
    let looks: [String: Look]

    /// Room for each spirit.
    static let width: CGFloat = 124
    static let height: CGFloat = 200
    /// What a wide hat may take beside the outer ones.
    static let brim: CGFloat = 24
    /// What a hat adds below a head.
    private static let hatRoom: CGFloat = 34

    private static let meterSize = CGSize(width: 64, height: 20)

    var body: some View {
        // One line for every level, under the lowest head and clear of the hats.
        let line = max(chorus.singers.map(\.depth).max() ?? 0, 0) + (looks.values.contains { $0.hat != nil } ? Self.hatRoom : 0) + 8
        GlassEffectContainer {
            HStack(spacing: 0) {
                ForEach(chorus.singers) { singer in
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        spirit(singer)
                            .opacity(chorus.isStill ? chorus.presence.value : 1)
                        meter(singer)
                            .scaleEffect(chorus.isStill ? 1 : 0.86 + 0.14 * chorus.presence.value)
                            .opacity(chorus.presence.value)
                            .position(x: Self.width / 2, y: line + Self.meterSize.height / 2)
                    }
                    .frame(width: Self.width, height: Self.height)
                }
            }
            .padding(.horizontal, Self.brim)
        }
        .environment(\.colorScheme, .dark)
        .accessibilityHidden(true)
    }

    private func spirit(_ singer: Chorus.Singer) -> some View {
        let shape = singer.spirit.shape
        return StagedSpirit(actor: singer.spirit, look: looks[singer.id] ?? Look(), pose: singer.pose, unit: singer.unit, hasShadow: false)
            .position(x: Self.width / 2, y: -shape.ground * shape.side * singer.unit / 2)
    }

    private func meter(_ singer: Chorus.Singer) -> some View {
        Capsule()
            .fill(.white.opacity(0.25))
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(singer.isMuted ? 0.35 : 1))
                    .frame(width: 44 * min(max(singer.volume.value, 0), 1))
            }
            .clipShape(.capsule)
            .frame(width: 44, height: 5)
            .frame(width: Self.meterSize.width, height: Self.meterSize.height)
            .glassEffect(.regular, in: .capsule)
    }
}
