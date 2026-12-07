import SwiftUI

/// The small text that names a figure on the overview.
struct DashboardLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .monospacedDigit()
            .lineLimit(1)
    }
}
