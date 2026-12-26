import Sprue
import SwiftUI

/// Software Update: what's new, then how far along it is.
struct SoftwareUpdate: View {
    let status: UpdateStatus

    var body: some View {
        UpdateView(app: "Kodama", status: status, notesURL: { URL(string: "https://github.com/felitrejos/kodama/blob/v\($0)/CHANGELOG.md")! }, tint: .rope) {
            ClearingBackdrop()
        }
        .scrollIndicators(.never)
    }
}
