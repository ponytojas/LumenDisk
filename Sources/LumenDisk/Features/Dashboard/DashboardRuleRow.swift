import SwiftUI

/// A line of the overview's lists. The separator under it doubles as a bar: the
/// heavy part is the row's share.
struct DashboardRuleRow: View {
    let title: String
    var subtitle: String?
    /// A second, quieter figure before the value, such as a percentage.
    var detail: String?
    let value: String
    /// The row's share, from 0 to 1, drawn on its separator.
    var fraction: Double?
    /// The last row of a list has the box's edge under it, and needs no separator.
    var isLast = false
    var action: (() -> Void)?

    @State private var isHovered = false

    var body: some View {
        if let action {
            Button(action: action) {
                row
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
        } else {
            row
        }
    }

    private var row: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: AppTheme.contentSpacing) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                Spacer(minLength: AppTheme.itemSpacing)
                if let detail {
                    Text(detail)
                        .foregroundStyle(.secondary)
                }
                Text(value)
                    .frame(minWidth: 72, alignment: .trailing)
            }
            .monospacedDigit()
            .padding(.vertical, AppTheme.itemSpacing)

            ShareRule(fraction: fraction, showsSeparator: fraction != nil || !isLast, growsIn: true)
        }
        .padding(.horizontal, DashboardStyle.inset)
        .background(isHovered ? AnyShapeStyle(.quaternary.opacity(0.6)) : AnyShapeStyle(.clear))
        .motion(AppMotion.highlight, value: isHovered)
        .contentShape(.rect)
    }
}
