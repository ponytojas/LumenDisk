import SwiftUI

struct CleanupOutcomeBanner: View {
    let outcome: CleanupOutcome
    let openBin: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: AppTheme.contentSpacing) {
            Image(systemName: outcome.failedTitles.isEmpty
                ? "checkmark.circle.fill"
                : "exclamationmark.triangle.fill")
                .foregroundStyle(outcome.failedTitles.isEmpty ? .green : .orange)
                .font(.title3)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .fontWeight(.medium)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            if outcome.movedCount > 0 {
                Button("Open Bin", action: openBin)
            }
            Button("Dismiss", systemImage: "xmark", action: dismiss)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, AppTheme.outerPadding)
        .padding(.vertical, AppTheme.contentSpacing)
        .background(.quinary)
    }

    private var headline: String {
        let size = outcome.byteCount.formatted(.byteCount(style: .file))
        let items = outcome.removedCount == 1
            ? String(localized: "1 item")
            : String(localized: "\(outcome.removedCount) items")
        if outcome.removedCount == 0 {
            return String(localized: "Nothing was removed")
        }
        if outcome.deletedCount == 0 {
            return String(localized: "Moved \(items) (\(size)) to the Bin")
        }
        return outcome.movedCount == 0
            ? String(localized: "Deleted \(items) (\(size))")
            : String(localized: "Removed \(items) (\(size))")
    }

    private var detail: String {
        if !outcome.failedTitles.isEmpty {
            let names = outcome.failedTitles.prefix(3).joined(separator: ", ")
            let extra = outcome.failedTitles.count > 3
                ? String(localized: " and \(outcome.failedTitles.count - 3) more")
                : ""
            return String(localized: "Could not remove: \(names)\(extra). They may be in use or protected by macOS.")
        }
        if outcome.movedCount == 0 {
            return String(localized: "That space is free now.")
        }
        return outcome.deletedCount == 0
            ? String(localized: "Empty the Bin to get the space back.")
            : String(localized: "\(outcome.movedCount) went to the Bin. Empty it to get that space back.")
    }
}
