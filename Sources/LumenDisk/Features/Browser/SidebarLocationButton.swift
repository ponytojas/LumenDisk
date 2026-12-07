import SwiftUI

struct SidebarLocationButton: View {
    let title: String
    let systemImage: String
    var isActive = false
    /// Shown at the trailing edge, such as the size of a scan kept in memory.
    var value: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: systemImage)
                    .lineLimit(1)
                Spacer(minLength: AppTheme.compactSpacing)
                if let value {
                    Text(value)
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .fontWeight(isActive ? .semibold : .regular)
        .listRowBackground(
            RoundedRectangle(cornerRadius: 6)
                .fill(isActive ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear))
                .padding(.horizontal, 10)
        )
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}
