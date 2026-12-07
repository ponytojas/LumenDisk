import SwiftUI

struct WelcomeView: View {
    let model: DiskBrowserModel

    var body: some View {
        VStack(spacing: AppTheme.outerPadding) {
            Image(systemName: "circle.hexagongrid.fill")
                .font(.system(size: 56))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)

            VStack(spacing: AppTheme.itemSpacing) {
                Text("See where your space went")
                    .font(.largeTitle.bold())
                Text("Scan a disk or a folder to map what fills it. Scanning only reads.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            HStack(spacing: AppTheme.contentSpacing) {
                Button("Scan Startup Disk", systemImage: "internaldrive", action: model.showStartupDisk)
                    .buttonStyle(.borderedProminent)
                Button("Scan Home", systemImage: "house", action: model.showHome)
                Button("Choose Folder…", systemImage: "folder", action: model.presentFolderPicker)
            }
            .controlSize(.large)

            Button("Or look for caches and build files to clean up", action: showCleanup)
                .buttonStyle(.link)

            if !model.savedEntries.isEmpty {
                Text("Scans from earlier are in the sidebar.")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(AppTheme.outerPadding * 2)
    }

    private func showCleanup() {
        model.section = .cleanup
    }
}
