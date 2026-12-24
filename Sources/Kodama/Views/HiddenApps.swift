import SwiftUI

/// The apps you hid, folded away under the others until you want one back.
struct HiddenApps: View {
    static let id = "hidden apps"

    let model: KodamaModel
    @Binding var isOpen: Bool
    @Binding var highlight: String?

    var body: some View {
        let apps = model.mixer.hiddenApps
        if !apps.isEmpty {
            Button { isOpen.toggle() } label: {
                HStack(spacing: 4) {
                    Text("\(apps.count) hidden")
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                    Spacer()
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .panelRow(Self.id, highlight: $highlight)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            if isOpen {
                ForEach(apps, id: \.id) { app in
                    Button { model.mixer.show(appID: app.id) } label: {
                        HStack(spacing: 10) {
                            Image(nsImage: .icon(ofApp: app.id))
                                .resizable()
                                .interpolation(.high)
                                .frame(width: Design.symbolSize, height: Design.symbolSize)
                                .opacity(0.5)
                            Text(app.name)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("Show")
                                .fontWeight(.medium)
                        }
                        .panelRow(Self.rowID(app.id), highlight: $highlight)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Show \(app.name)")
                    .transition(.opacity)
                }
            }
        }
    }

    static func rowID(_ appID: String) -> String {
        "hidden \(appID)"
    }
}

extension NSImage {
    /// An installed app's icon, or the plain one for an app that's gone.
    static func icon(ofApp id: String) -> NSImage {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        return url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .application)
    }
}
