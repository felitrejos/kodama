import SwiftUI

/// A speaker in a list, with an eye for whether the menu shows it.
struct ListedRow<Icon: View, Trailing: View>: View {
    let name: String
    var detail: String?
    var isDimmed = false
    /// Opens its own page.
    var open: (() -> Void)?
    @ViewBuilder let icon: Icon
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 9) {
            icon
                .opacity(isDimmed ? 0.45 : 1)
            Text(name)
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(isDimmed ? .secondary : .primary)
            Spacer(minLength: 16)
            if let detail {
                Text(detail)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            trailing
            if let open {
                Button(action: open) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dress \(name)")
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 12)
        .frame(height: 41)
        .contentShape(.rect)
        .onTapGesture { open?() }
        .accessibilityElement(children: .contain)
    }
}

/// An open eye while the menu shows something, crossed out while it doesn't.
struct EyeButton: View {
    let name: String
    @Binding var isShown: Bool

    var body: some View {
        RowButton(symbol: isShown ? "eye" : "eye.slash", help: isShown ? "Hide from the menu" : "Show in the menu") {
            isShown.toggle()
        }
        .accessibilityLabel("Show \(name) in the menu")
        .accessibilityValue(isShown ? "On" : "Off")
    }
}

struct RowButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isHovered ? .primary : .secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 28, height: 28)
                .background(isHovered ? SettingsColor.selection : .clear, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
    }
}
