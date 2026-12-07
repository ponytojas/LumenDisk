import Foundation

struct VolumeCapacity: Sendable {
    let name: String
    let totalByteCount: Int64
    /// Free space counting what macOS would clear on demand.
    let availableByteCount: Int64
    /// The part of the free space that is still occupied by things macOS can discard,
    /// such as local snapshots and caches it manages.
    let purgeableByteCount: Int64

    var usedByteCount: Int64 {
        max(0, totalByteCount - availableByteCount)
    }

    var usedFraction: Double {
        totalByteCount > 0 ? Double(usedByteCount) / Double(totalByteCount) : 0
    }

    static func startupDisk() -> VolumeCapacity? {
        let url = URL(filePath: "/", directoryHint: .isDirectory)
        guard let values = try? url.resourceValues(forKeys: [
            .volumeLocalizedNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey
        ]),
            let total = values.volumeTotalCapacity,
            let available = values.volumeAvailableCapacityForImportantUsage
        else { return nil }

        return VolumeCapacity(
            name: values.volumeLocalizedName ?? String(localized: "Startup Disk"),
            totalByteCount: Int64(total),
            availableByteCount: available,
            purgeableByteCount: max(0, available - Int64(values.volumeAvailableCapacity ?? Int(available)))
        )
    }
}
