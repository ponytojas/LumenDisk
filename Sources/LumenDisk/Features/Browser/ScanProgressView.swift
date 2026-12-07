import SwiftUI

/// The whole-window screen of a scan or an update in progress: the size found so far
/// as the headline, a bar when there is something to measure against, and the counts.
struct ScanProgressView: View {
    let model: DiskBrowserModel

    /// One roll of the digits lasts as long as the wait for the next numbers, so
    /// they count without piling one change on another.
    private static let roll = Animation.smooth(duration: DiskBrowserModel.progressInterval)

    private var isScan: Bool {
        model.isScanning
    }

    private var update: ScanUpdateProgress {
        model.updateProgress
    }

    /// A scan counts up from nothing; an update shows the scan it is working on.
    private var byteCount: Int64 {
        isScan ? model.progress.discoveredBytes : model.root?.byteCount ?? 0
    }

    private var fileCount: Int {
        isScan ? model.progress.fileCount : model.root?.indexedFileCount ?? 0
    }

    private var directoryCount: Int {
        isScan ? model.progress.directoryCount : model.root?.indexedDirectoryCount ?? 0
    }

    private var fraction: Double? {
        isScan ? model.scanFraction : update.fraction
    }

    var body: some View {
        let size = AppTheme.split(byteCount)

        VStack(spacing: AppTheme.sectionSpacing) {
            Text(title)
                .font(.title2.bold())
                .lineLimit(1)
                .contentTransition(.opacity)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(size.number)
                    .font(AppTheme.figure(64))
                    .contentTransition(.numericText(value: Double(byteCount)))
                Text(size.unit)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .lineLimit(1)
            .motion(Self.roll, value: byteCount)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(byteCount.formatted(.byteCount(style: .file)))

            ProgressBar(fraction: fraction)
                .frame(width: 320)
                .motion(.linear(duration: DiskBrowserModel.progressInterval), value: fraction)

            HStack(spacing: AppTheme.outerPadding) {
                count(fileCount, systemImage: "doc", help: "Files")
                count(directoryCount, systemImage: "folder", help: "Folders")
                if model.progress.inaccessibleCount > 0 {
                    count(
                        model.progress.inaccessibleCount,
                        systemImage: "lock",
                        help: "Items that could not be read"
                    )
                }
            }
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .motion(Self.roll, value: fileCount + directoryCount)

            VStack(spacing: AppTheme.compactSpacing) {
                if let status {
                    Text(status)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .contentTransition(.opacity)
                        .motion(AppMotion.screen, value: status)
                }
                Text(isScan ? model.progress.currentPath : update.currentPath)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .opacity(update.isComplete && !isScan ? 0 : 1)
            }
            .frame(maxWidth: 560)

            // Kept in place once there is nothing left to stop, so the rest stays put.
            Button("Stop", systemImage: "stop.fill", action: model.stopScanning)
                .controlSize(.large)
                .opacity(isWorking ? 1 : 0)
                .disabled(!isWorking)
        }
        .padding(AppTheme.outerPadding)
        .motion(AppMotion.screen, value: update.isComplete)
    }

    private var isWorking: Bool {
        model.isScanning || model.isUpdating
    }

    private var title: String {
        if isScan {
            return String(localized: "Mapping \(model.rootTitle)")
        }
        return update.isComplete
            ? String(localized: "\(model.rootTitle) is up to date")
            : String(localized: "Updating \(model.rootTitle)")
    }

    /// What an update is doing, or how it ended. A scan's numbers speak for it.
    private var status: String? {
        guard !isScan else { return nil }
        let changed = update.changedDirectoryCount
        if update.isComplete {
            let read = update.refreshedDirectoryCount
            if read == 0 {
                return String(localized: "Nothing changed")
            }
            return read == 1
                ? String(localized: "1 folder read again")
                : String(localized: "\(read.formatted()) folders read again")
        }
        if changed == 0 {
            return String(localized: "Reading what changed…")
        }
        return changed == 1
            ? String(localized: "Reading 1 changed folder…")
            : String(localized: "Reading \(changed.formatted()) changed folders…")
    }

    private func count(_ value: Int, systemImage: String, help: LocalizedStringKey) -> some View {
        Label {
            Text(value, format: .number)
                .contentTransition(.numericText(value: Double(value)))
        } icon: {
            Image(systemName: systemImage)
        }
        .help(help)
    }
}
