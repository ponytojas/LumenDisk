import Charts
import SwiftUI

/// The startup disk's free space day by day: one line, and today marked.
struct DashboardTrendView: View {
    let statistics: UsageStatistics
    /// The colour of the disk's bar, which marks today.
    let tint: Color

    private var samples: [FreeSpaceSample] {
        statistics.samples
    }

    var body: some View {
        DashboardSection(title: String(localized: "Free Space")) {
            if samples.count > 1 {
                Text("\(samples.count) days on record")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } content: {
            Group {
                if samples.count > 1 {
                    chart
                } else {
                    Text("Lumen notes the free space once a day while it is open. The line starts on the second day.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(DashboardStyle.inset)
        }
    }

    private var chart: some View {
        Chart {
            ForEach(samples) { sample in
                LineMark(
                    x: .value("Day", sample.day, unit: .day),
                    y: .value("Free", Self.gigabytes(sample.availableByteCount))
                )
                // A colour, not a style: the chart would resolve a style to its tint.
                .foregroundStyle(Color.primary)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }

            // Today, in the colour of the disk's bar.
            if let last = samples.last {
                PointMark(
                    x: .value("Day", last.day, unit: .day),
                    y: .value("Free", Self.gigabytes(last.availableByteCount))
                )
                .symbol {
                    Circle()
                        .fill(tint)
                        .strokeBorder(Color.primary, lineWidth: 1.5)
                        .frame(width: 10, height: 10)
                }
            }
        }
        .chartYScale(domain: Self.domain(of: samples))
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let gigabytes = value.as(Double.self) {
                        Text(Int64(gigabytes * 1_000_000_000).formatted(.byteCount(style: .file)))
                    }
                }
            }
        }
        .chartXAxis {
            // Aligned, so the last day's label stays inside the box.
            AxisMarks(preset: .aligned, values: .automatic(desiredCount: 4)) { _ in
                AxisTick()
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
            }
        }
        // As tall as the section beside it allows.
        .frame(minHeight: 150, idealHeight: 150, maxHeight: .infinity)
        .accessibilityLabel("Free space by day")
    }

    private static func gigabytes(_ byteCount: Int64) -> Double {
        Double(byteCount) / 1_000_000_000
    }

    /// The range of the readings with some air around it, so a small change still
    /// reads as a line and not as a flat edge.
    static func domain(of samples: [FreeSpaceSample]) -> ClosedRange<Double> {
        let values = samples.map { gigabytes($0.availableByteCount) }
        guard let lowest = values.min(), let highest = values.max() else { return 0...1 }
        let margin = max(1, (highest - lowest) * 0.2)
        return max(0, lowest - margin)...(highest + margin)
    }
}
