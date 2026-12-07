import SwiftUI

/// What one of the tools found, or an offer to run it.
struct DashboardAnalysisCell: View {
    let section: AppSection
    /// The size the tool arrived at, or `nil` when it has not run.
    let byteCount: Int64?
    /// Shown in place of the size, when the result is not a size worth showing.
    var word: String?
    let detail: String
    var isWorking = false
    let actionTitle: String
    var isActionDisabled = false
    let action: () -> Void

    private static let figureSize: Double = 28

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.itemSpacing) {
            Label {
                Text(section.title)
                    .foregroundStyle(.secondary)
            } icon: {
                Image(systemName: section.systemImage)
                    .foregroundStyle(.tint)
                    // The symbols differ in height; the cells' lines should not.
                    .frame(width: 16, height: 16)
            }
            .font(.subheadline.weight(.medium))

            Group {
                if isWorking {
                    ProgressView()
                        .controlSize(.small)
                } else if let word {
                    Text(word)
                        .font(AppTheme.figure(Self.figureSize))
                } else if let byteCount {
                    let size = AppTheme.split(byteCount)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(size.number)
                            .font(AppTheme.figure(Self.figureSize))
                            .contentTransition(.numericText())
                        Text(size.unit)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                } else {
                    Text("—")
                        .font(AppTheme.figure(Self.figureSize))
                        .foregroundStyle(.tertiary)
                        .accessibilityLabel("Not run yet")
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(height: 34, alignment: .leading)
            .motion(AppMotion.figure, value: byteCount)
            .motion(AppMotion.layout, value: isWorking)

            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(3, reservesSpace: true)

            Button(actionTitle, action: action)
                .disabled(isWorking || isActionDisabled)
        }
        .padding(DashboardStyle.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}
