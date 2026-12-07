import SwiftUI

/// The title block at the top of each tool's screen.
struct ToolHeaderView<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: AppTheme.sectionSpacing) {
            VStack(alignment: .leading, spacing: AppTheme.compactSpacing) {
                Text(title)
                    .font(.largeTitle.bold())
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: AppTheme.sectionSpacing)

            trailing
        }
        .controlSize(.large)
        .padding(.horizontal, AppTheme.outerPadding)
        .padding(.top, AppTheme.itemSpacing)
        .padding(.bottom, AppTheme.sectionSpacing)
    }
}
