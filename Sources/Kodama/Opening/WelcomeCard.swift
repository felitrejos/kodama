import SwiftUI

/// The last thing the opening shows, beside the open panel.
struct WelcomeCard: View {
    static let size = CGSize(width: 330, height: 184)

    let done: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text("It lives up here now")
                .font(.system(size: 20, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            SettingCard {
                LoginItem()
            }
            Button(action: done) {
                Text("Done")
                    .padding(.horizontal, 10)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(Color.rope)
            .keyboardShortcut(.defaultAction)
        }
        .padding(22)
        .frame(maxHeight: .infinity)
    }
}
