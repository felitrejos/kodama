import SwiftUI

/// Align: timing each speaker with a chirp and the Mac's microphone, then keeping them in
/// step by listening to the music now and then. Shown while two or more speakers play in sync,
/// and says so once they've been timed; a click then times them again.
struct AlignButton: View {
    static let id = "align"
    /// The corner of the clearing it takes up.
    static let reservedSize = CGSize(width: 96, height: 36)

    let model: KodamaModel
    @Binding var highlight: String?

    var body: some View {
        Button(action: model.alignment.calibrateOrCancel) {
            HStack(spacing: 6) {
                if let progress = model.alignment.calibration {
                    Circle()
                        .trim(from: 0, to: max(progress.fraction, 0.04))
                        .stroke(.primary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .background(Circle().stroke(.quaternary, lineWidth: 2))
                        .frame(width: 11, height: 11)
                        .animation(.smooth, value: progress.fraction)
                    Text("Cancel")
                } else {
                    switch model.alignment.status {
                    case .syncing:
                        Text("Syncing…")
                    case .unaligned:
                        Text("Align")
                    case .aligned:
                        Text("Aligned")
                    case .inStep:
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                        Text("In sync")
                    }
                }
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 24)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .overlay {
            if highlight == Self.id {
                Capsule().strokeBorder(.white.opacity(0.5))
            }
        }
        .help(status)
        .accessibilityLabel(model.alignment.isCalibrating ? "Cancel aligning" : "Align speakers")
        .accessibilityValue(status)
    }

    private var status: String {
        if let progress = model.alignment.calibration {
            return progress.output.map { "Listening to \(model.store.settings.name(of: $0))…" } ?? "Getting ready…"
        }
        switch model.alignment.status {
        case .syncing:
            return "Listening to your music to line them up. Wireless speakers take a minute or two the first time"
        case .unaligned where model.alignment.isOutOfEarshot:
            return "Kodama couldn't hear every speaker over the music. Click to try with a short chirp from each"
        case .unaligned:
            return "Kodama lines them up by listening to your music. Click to do it now, with a short chirp from each"
        case .aligned, .inStep:
            break
        }
        let calibratedAt = model.rooms.alignment?.calibratedAt
        if let check = model.alignment.lastSyncCheck, check.speakers == model.rooms.playingSet, check.date > calibratedAt ?? .distantPast {
            return "Kept in sync, checked \(check.date.formatted(.relative(presentation: .named)))"
        }
        guard let calibratedAt else {
            return "Click to align again"
        }
        return "Aligned \(calibratedAt.formatted(.relative(presentation: .named))). Click to align again"
    }
}

/// Why aligning didn't work, under the clearing.
struct AlignProblem: View {
    let problem: Problems.Problem

    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 8) {
            ProblemLabel(problem: problem.message)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            if problem.fix == .openMicrophoneSettings {
                Button("Open Settings") {
                    openURL(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                }
                .controlSize(.small)
            }
        }
        .padding(.horizontal, Design.rowInset)
        .padding(.vertical, 6)
    }
}
