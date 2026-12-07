import SwiftUI

struct ScanSidebarView: View {
    let model: DiskBrowserModel

    private struct Location: Identifiable {
        let title: String
        let systemImage: String
        let url: URL

        var id: String {
            url.path
        }
    }

    private let locations = [
        Location(
            title: String(localized: "Startup Disk"),
            systemImage: "internaldrive",
            url: URL(filePath: "/", directoryHint: .isDirectory)
        ),
        Location(
            title: String(localized: "Home"),
            systemImage: "house",
            url: FileManager.default.homeDirectoryForCurrentUser
        ),
        Location(title: String(localized: "Downloads"), systemImage: "arrow.down.circle", url: .downloadsDirectory),
        Location(
            title: String(localized: "Applications"),
            systemImage: "square.grid.2x2",
            url: URL(filePath: "/Applications", directoryHint: .isDirectory)
        )
    ]

    var body: some View {
        List {
            Section {
                SidebarLocationButton(
                    title: AppSection.dashboard.title,
                    systemImage: AppSection.dashboard.systemImage,
                    isActive: model.section == .dashboard
                ) {
                    model.section = .dashboard
                }
            }

            Section("Locations") {
                ForEach(locations) { location in
                    locationButton(
                        title: location.title,
                        systemImage: location.systemImage,
                        url: location.url
                    )
                }

                // Folders scanned through "Choose Folder" stay reachable afterwards.
                ForEach(otherFolders) { folder in
                    locationButton(title: folder.title, systemImage: "folder", url: folder.url)
                }

                SidebarLocationButton(
                    title: String(localized: "Choose Folder…"),
                    systemImage: "folder.badge.plus",
                    action: model.presentFolderPicker
                )
            }
            .disabled(!model.canStartScan)

            Section("Tools") {
                ForEach(AppSection.allCases.filter { $0 != .browser && $0 != .dashboard }) { section in
                    SidebarLocationButton(
                        title: section.title,
                        systemImage: section.systemImage,
                        isActive: model.section == section
                    ) {
                        model.section = section
                    }
                }
            }

            if let root = model.root {
                Section("Current Scan") {
                    LabeledContent("Items") {
                        Text((root.indexedFileCount + root.indexedDirectoryCount).formatted())
                    }
                    if root.collapsedDependencyCount > 0 {
                        LabeledContent("Collapsed folders") {
                            Text(root.collapsedDependencyCount.formatted())
                        }
                        .help("Dependency and build folders are measured but not listed item by item.")
                    }
                    if let date = model.activeRecord?.date {
                        LabeledContent("Scanned") {
                            Text(date, format: .relative(presentation: .named))
                        }
                        .help("Results are kept, also between launches. Update them with ⌘R.")
                    }
                    if model.progress.inaccessibleCount > 0 {
                        LabeledContent("Not readable") {
                            Text(model.progress.inaccessibleCount.formatted())
                        }
                        Button("Grant Full Disk Access…", action: model.openFullDiskAccessSettings)
                            .buttonStyle(.link)
                            .help("macOS hides some folders from apps until you allow it.")
                    }
                }
                .monospacedDigit()
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            if let volume = model.startupVolume {
                VolumeCapacityView(volume: volume)
                    .padding(AppTheme.sectionSpacing)
            }
        }
    }

    private func locationButton(title: String, systemImage: String, url: URL) -> some View {
        SidebarLocationButton(
            title: title,
            systemImage: systemImage,
            isActive: isActive(url),
            value: size(of: url)
        ) {
            model.open(url)
        }
        .help(help(for: url))
        .contextMenu {
            if isKept(url) {
                Button("Forget This Scan", systemImage: "trash") {
                    model.forgetScan(atPath: url.path)
                }
            }
        }
    }

    private struct Folder: Identifiable {
        let title: String
        let url: URL

        var id: String {
            url.path
        }
    }

    /// Scanned folders that are not one of the fixed locations, in memory or on disk.
    private var otherFolders: [Folder] {
        let fixedPaths = Set(locations.map(\.id))
        var folders: [String: Folder] = [:]
        for entry in model.savedEntries {
            folders[entry.path] = Folder(title: entry.title, url: entry.url)
        }
        for record in model.records {
            folders[record.url.path] = Folder(title: record.title, url: record.url)
        }
        return folders.values
            .filter { !fixedPaths.contains($0.id) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private func isActive(_ url: URL) -> Bool {
        model.section == .browser && model.scannedURL?.path == url.path
    }

    private func isKept(_ url: URL) -> Bool {
        model.record(forPath: url.path) != nil || model.savedEntry(forPath: url.path) != nil
    }

    private func size(of url: URL) -> String? {
        let byteCount = model.record(forPath: url.path)?.root.byteCount
            ?? model.savedEntry(forPath: url.path)?.byteCount
        return byteCount?.formatted(.byteCount(style: .file))
    }

    private func help(for url: URL) -> String {
        if model.record(forPath: url.path) != nil {
            return String(localized: "Show the scan in memory. Update it with ⌘R.")
        }
        if let entry = model.savedEntry(forPath: url.path) {
            return String(localized: "Open the scan saved \(entry.date.formatted(.relative(presentation: .named))).")
        }
        return String(localized: "Scan \(url.path)")
    }
}
