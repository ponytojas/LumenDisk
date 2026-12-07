import SwiftUI

/// Shown until a folder has been scanned: build artifacts and worktrees are found in the
/// index a scan produces.
struct CleanupScanPrompt: View {
    let isScanning: Bool
    let showHome: () -> Void
    let chooseFolder: () -> Void

    var body: some View {
        HStack(spacing: AppTheme.sectionSpacing) {
            Image(systemName: "shippingbox")
                .font(.title)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppTheme.compactSpacing) {
                Text("Find build files and old worktrees")
                    .font(.headline)
                Text("Scan your home folder, or the folder that holds your projects, to list their dependencies, build output, and Git worktrees here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            if isScanning {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button("Scan Home", action: showHome)
                Button("Choose Folder…", action: chooseFolder)
            }
        }
        .padding(AppTheme.sectionSpacing)
        .background(.quinary, in: RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
    }
}
