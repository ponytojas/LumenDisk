import SwiftUI

/// One of the overview's shortcuts.
struct DashboardActionCell: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: AppTheme.contentSpacing) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(height: 22)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .fontWeight(.medium)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
            }
            .padding(AppTheme.contentSpacing)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(DashboardTileButtonStyle(isHovered: isHovered))
        .onHover { isHovered = $0 }
        .help(subtitle)
    }
}
