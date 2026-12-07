import SwiftUI

/// The startup disk, at the head of the overview: free space as the page's headline,
/// the disk as a bar, and the figures behind both.
struct DashboardDiskView: View {
    let volume: VolumeCapacity
    let statistics: UsageStatistics
    let isWide: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress = 0.0

    /// Free space nothing occupies at all.
    private var emptyByteCount: Int64 {
        max(0, volume.availableByteCount - volume.purgeableByteCount)
    }

    private var purgeableFraction: Double {
        volume.totalByteCount > 0 ? Double(volume.purgeableByteCount) / Double(volume.totalByteCount) : 0
    }

    private var tint: Color {
        AppTheme.capacityColor(usedFraction: volume.usedFraction)
    }

    var body: some View {
        let free = AppTheme.split(volume.availableByteCount)
        let total = volume.totalByteCount.formatted(.byteCount(style: .file))

        VStack(alignment: .leading, spacing: AppTheme.contentSpacing) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Label(volume.name, systemImage: "internaldrive")
                        .font(.headline)
                    Spacer(minLength: AppTheme.itemSpacing)
                    Text("\(volume.usedFraction.formatted(.percent.precision(.fractionLength(0)))) used")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(free.number)
                        .font(AppTheme.figure(isWide ? 64 : 52))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(free.unit)
                        .font(.system(size: isWide ? 28 : 24, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text("free of \(total)")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .motion(AppMotion.figure, value: volume.availableByteCount)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(volume.availableByteCount.formatted(.byteCount(style: .file))) free of \(total)")
            }

            DiskGauge(
                usedFraction: volume.usedFraction,
                purgeableFraction: purgeableFraction,
                tint: tint,
                progress: progress
            )
            .motion(AppMotion.draw, value: volume.usedFraction)

            DashboardFigureStrip(figures: figures, tint: tint)
                .padding(.top, AppTheme.compactSpacing)
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : AppMotion.draw) {
                progress = 1
            }
        }
    }

    private var figures: [DashboardFigure] {
        var figures = [
            DashboardFigure(
                label: String(localized: "Used"),
                value: volume.usedByteCount.formatted(.byteCount(style: .file)),
                swatch: .used
            ),
            DashboardFigure(
                label: String(localized: "Purgeable"),
                value: volume.purgeableByteCount.formatted(.byteCount(style: .file)),
                swatch: .purgeable,
                help: String(localized: "Local snapshots and caches macOS clears on demand. Counted as free; striped on the bar.")
            ),
            DashboardFigure(
                label: String(localized: "Empty"),
                value: emptyByteCount.formatted(.byteCount(style: .file)),
                swatch: .empty
            )
        ]
        if let change = statistics.freeSpaceChange {
            let day = change.since.formatted(.dateTime.day().month(.abbreviated))
            figures.append(
                DashboardFigure(
                    label: String(localized: "Free since \(day)"),
                    value: FileRowView.signed(change.byteCount),
                    shortLabel: String(localized: "Since \(day)"),
                    help: String(localized: "How free space changed since the first day on record.")
                )
            )
        }
        if statistics.removedItemCount > 0 {
            let count = statistics.removedItemCount
            figures.append(
                DashboardFigure(
                    label: String(localized: "Removed with Lumen"),
                    value: statistics.removedByteCount.formatted(.byteCount(style: .file)),
                    shortLabel: String(localized: "Removed"),
                    help: (count == 1 ? String(localized: "1 item") : String(localized: "\(count.formatted()) items"))
                        + (statistics.firstRemovalDate.map {
                            String(localized: " since \($0.formatted(date: .abbreviated, time: .omitted))")
                        } ?? "")
                )
            )
        }
        return figures
    }
}
