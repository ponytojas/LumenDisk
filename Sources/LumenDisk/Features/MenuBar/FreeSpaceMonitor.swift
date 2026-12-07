import Foundation
import Observation
import UserNotifications

/// Watches the startup disk's free space for the menu bar item, and warns once each
/// time it falls below the user's threshold.
@MainActor
@Observable
final class FreeSpaceMonitor {
    private(set) var volume = VolumeCapacity.startupDisk()

    @ObservationIgnored
    private let settings: AppSettings
    @ObservationIgnored
    private let statistics: UsageStatistics?
    @ObservationIgnored
    private var timer: Timer?
    /// Set once a warning is out, until free space is back above the threshold.
    @ObservationIgnored
    private var hasWarned = false

    init(settings: AppSettings, statistics: UsageStatistics? = nil) {
        self.settings = settings
        self.statistics = statistics
    }

    var freeSpaceText: String {
        volume?.availableByteCount.formatted(.byteCount(style: .file)) ?? "—"
    }

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        refresh()
    }

    func refresh() {
        volume = VolumeCapacity.startupDisk()
        guard let volume else { return }
        statistics?.recordFreeSpace(volume.availableByteCount)
        let shouldWarn = Self.shouldWarn(
            availableByteCount: volume.availableByteCount,
            thresholdGigabytes: settings.lowSpaceThresholdGigabytes,
            hasWarned: &hasWarned
        )
        if shouldWarn {
            warn(volume)
        }
    }

    /// Whether to warn now. One warning per fall below the threshold: `hasWarned`
    /// stays set until free space has recovered.
    static func shouldWarn(
        availableByteCount: Int64,
        thresholdGigabytes: Int,
        hasWarned: inout Bool
    ) -> Bool {
        guard thresholdGigabytes > 0 else {
            hasWarned = false
            return false
        }
        let isLow = availableByteCount < Int64(thresholdGigabytes) * 1_000_000_000
        defer { hasWarned = isLow }
        return isLow && !hasWarned
    }

    /// Asks for permission to show the warning. Called when the user sets a threshold.
    func requestNotificationPermission() {
        guard Self.canNotify else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func warn(_ volume: VolumeCapacity) {
        guard Self.canNotify else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "\(volume.name) is running low on space")
        content.body = String(localized: "\(freeSpaceText) free. Open LumenDisk to see what can go.")
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "low-space", content: content, trigger: nil)
        )
    }

    /// Notifications need an app bundle; a bare executable, as in tests, has none.
    private static var canNotify: Bool {
        Bundle.main.bundleIdentifier != nil
    }
}
