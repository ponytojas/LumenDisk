import Charts
import SwiftUI

/// How the size of the scanned folder has moved, one point per day it was scanned.
struct DashboardSizeHistoryView: View {
    let samples: [ScanSizeSample]

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.compactSpacing) {
            if let first = samples.first, let last = samples.last {
                DashboardLabel(
                    String(localized: "\(FileRowView.signed(last.byteCount - first.byteCount)) since \(first.day.formatted(.dateTime.day().month(.abbreviated)))  ·  scanned on \(samples.count) days")
                )
                .foregroundStyle(.secondary)
            }

            Chart {
                ForEach(samples) { sample in
                    LineMark(
                        x: .value("Day", sample.day, unit: .day),
                        y: .value("Size", Double(sample.byteCount))
                    )
                    // A colour, not a style: the chart would resolve a style to its tint.
                    .foregroundStyle(Color.primary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
                if let last = samples.last {
                    PointMark(
                        x: .value("Day", last.day, unit: .day),
                        y: .value("Size", Double(last.byteCount))
                    )
                    .symbolSize(30)
                    .foregroundStyle(Color.primary)
                }
            }
            .chartYScale(domain: Self.domain(of: samples))
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(preset: .aligned, values: .automatic(desiredCount: 3)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .frame(height: 64)
            .accessibilityLabel("Size of the folder by day")
        }
    }

    /// The range of the sizes with some air around it, so a small change still reads
    /// as a line and not as a flat edge.
    static func domain(of samples: [ScanSizeSample]) -> ClosedRange<Double> {
        let values = samples.map { Double($0.byteCount) }
        guard let lowest = values.min(), let highest = values.max() else { return 0...1 }
        let margin = max(1, (highest - lowest) * 0.2, highest * 0.01)
        return max(0, lowest - margin)...(highest + margin)
    }
}
