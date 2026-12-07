import SwiftUI

/// Figures side by side in columns of the same width, a separator between them.
struct DashboardFigureStrip: View {
    let figures: [DashboardFigure]
    /// The colour of the swatches, which is the colour of the bar they explain.
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(figures.enumerated()), id: \.element.id) { index, figure in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if let swatch = figure.swatch {
                            DashboardSwatch(kind: swatch, tint: tint)
                        }
                        ViewThatFits(in: .horizontal) {
                            DashboardLabel(figure.label)
                            if let shortLabel = figure.shortLabel {
                                DashboardLabel(shortLabel)
                            }
                        }
                    }
                    .foregroundStyle(.secondary)

                    Text(figure.value)
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                        .motion(AppMotion.figure, value: figure.value)
                }
                .padding(.leading, index == 0 ? 0 : DashboardStyle.inset)
                .padding(.trailing, AppTheme.itemSpacing)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    if index > 0 {
                        // A divider would lie flat here: an overlay gives it no axis.
                        Rectangle()
                            .fill(.separator)
                            .frame(width: 1)
                    }
                }
                .help(figure.help ?? "")
                .accessibilityElement(children: .combine)
            }
        }
    }
}
