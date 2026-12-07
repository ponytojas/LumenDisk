import SwiftUI

struct VolumeCapacityView: View {
    let volume: VolumeCapacity

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(volume.name, systemImage: "internaldrive")
                    .lineLimit(1)
                Spacer()
                Text(volume.usedFraction, format: .percent.precision(.fractionLength(0)))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.medium))

            CapacityBar(
                fraction: volume.usedFraction,
                tint: AppTheme.capacityColor(usedFraction: volume.usedFraction)
            )

            Text("\(volume.availableByteCount.formatted(.byteCount(style: .file))) free of \(volume.totalByteCount.formatted(.byteCount(style: .file)))")
            .font(.caption)
            .foregroundStyle(.secondary)

            if volume.purgeableByteCount >= 1_000_000_000 {
                Text("\(volume.purgeableByteCount.formatted(.byteCount(style: .file))) of it purgeable")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .help("Space macOS frees on demand, such as local snapshots. It is already counted as free.")
            }
        }
        .accessibilityElement(children: .combine)
    }
}
