import AppKit
import SwiftUI
import Testing
@testable import LumenDisk

/// Renders the main screens to PNG files for visual review, without launching the app.
/// Skipped unless `LUMEN_SNAPSHOT_DIR` names an output folder:
///
///     LUMEN_SNAPSHOT_DIR=/tmp/lumen swift test --filter SnapshotTests
///
/// `LUMEN_SNAPSHOT_SCAN` chooses the folder to scan (default `/Library`). The sidebar is
/// missing from the images, and the Settings window is not rendered at all: AppKit does
/// not draw lists or grouped forms in a window that is off screen.
@MainActor
struct SnapshotTests {
    nonisolated private static let outputPath = ProcessInfo.processInfo.environment["LUMEN_SNAPSHOT_DIR"]
    nonisolated private static let scanPath = ProcessInfo.processInfo.environment["LUMEN_SNAPSHOT_SCAN"]
        ?? "/Library"

    @Test(.enabled(if: outputPath != nil))
    func rendersTheMainScreens() async throws {
        let outputURL = URL(filePath: try #require(Self.outputPath), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
        _ = NSApplication.shared

        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let suffix = appearance == .aqua ? "light" : "dark"
            let storeURL = FileManager.default.temporaryDirectory
                .appending(path: "lumen-snapshots-\(UUID().uuidString)", directoryHint: .isDirectory)
            defer { try? FileManager.default.removeItem(at: storeURL) }
            let model = DiskBrowserModel(
                statistics: makeStatistics(),
                store: try await makeStore(at: storeURL)
            )
            let window = makeWindow(DiskBrowserView(model: model), appearance: appearance)

            try await snapshot(window, to: outputURL.appending(path: "overview-empty-\(suffix).png"))

            model.section = .browser
            try await snapshot(window, to: outputURL.appending(path: "welcome-\(suffix).png"))

            model.startScan(at: URL(filePath: Self.scanPath, directoryHint: .isDirectory))
            try await snapshot(window, to: outputURL.appending(path: "scanning-\(suffix).png"))
            while model.isScanning {
                try await Task.sleep(for: .milliseconds(50))
            }
            try await snapshot(window, to: outputURL.appending(path: "browser-\(suffix).png"))

            // An update takes the screen while it runs and for a moment after.
            model.update()
            try await snapshot(window, to: outputURL.appending(path: "updating-\(suffix).png"))
            while model.isUpdating || model.isScanning {
                try await Task.sleep(for: .milliseconds(50))
            }
            try await snapshot(window, to: outputURL.appending(path: "updated-\(suffix).png"))
            try await Task.sleep(for: .seconds(1))

            if let folder = model.displayedChildren.first(where: \.canNavigate) {
                model.navigate(to: folder)
                try await snapshot(window, to: outputURL.appending(path: "folder-\(suffix).png"))
            }

            model.section = .cleanup
            await model.showCleanup()
            try await snapshot(window, to: outputURL.appending(path: "cleanup-\(suffix).png"))

            // A second view with the always-present sections folded away, so the ones
            // that come from the scan are on screen.
            model.cleanup.collapsedCategories = [.developerCaches, .appCaches, .logs]
            try await snapshot(window, to: outputURL.appending(path: "cleanup-scan-\(suffix).png"))

            model.cleanup.collapsedCategories.insert(.projectArtifacts)
            try await snapshot(window, to: outputURL.appending(path: "cleanup-worktrees-\(suffix).png"))

            model.section = .largeFiles
            try await snapshot(window, to: outputURL.appending(path: "large-files-\(suffix).png"))

            model.section = .duplicates
            try await snapshot(window, to: outputURL.appending(path: "duplicates-\(suffix).png"))

            model.section = .apps
            while !model.uninstaller.hasLoaded {
                try await Task.sleep(for: .milliseconds(50))
            }
            if let app = model.uninstaller.apps.dropFirst(2).first {
                await model.uninstaller.toggle(app)
            }
            try await snapshot(window, to: outputURL.appending(path: "apps-\(suffix).png"))

            // Last, so the overview has the tools' results to show.
            model.section = .dashboard
            try await snapshot(window, to: outputURL.appending(path: "overview-\(suffix).png"))

            // Tall enough for the whole page, then at the narrowest the window gets.
            window.setContentSize(NSSize(width: 1280, height: 1560))
            try await snapshot(window, to: outputURL.appending(path: "overview-full-\(suffix).png"))
            window.setContentSize(NSSize(width: 960, height: 2000))
            try await snapshot(window, to: outputURL.appending(path: "overview-narrow-\(suffix).png"))
        }
    }

    /// A store that already holds earlier, made-up scans of the folder the screens
    /// show, so its size has a history to draw.
    private func makeStore(at url: URL) async throws -> ScanStore {
        let store = ScanStore(directory: url)
        let megabytes: [Int64] = [9_200, 9_900, 10_400, 10_100, 11_800, 12_600, 12_300, 13_100]
        for (index, size) in megabytes.enumerated() {
            try await store.save(
                ScanRecord(
                    url: URL(filePath: Self.scanPath, directoryHint: .isDirectory),
                    title: FileNode.splitPath(Self.scanPath).name,
                    root: .directory(
                        parentPath: FileNode.splitPath(Self.scanPath).parentPath,
                        name: FileNode.splitPath(Self.scanPath).name,
                        ownByteCount: size * 1_000_000,
                        children: []
                    ),
                    inaccessibleCount: 0,
                    date: .now - TimeInterval(megabytes.count - index) * 3 * 86_400
                )
            )
        }
        return store
    }

    /// Three weeks of made-up history that ends at today's real free space, so the
    /// trend has something to draw.
    private func makeStatistics() -> UsageStatistics {
        let statistics = UsageStatistics()
        let today = VolumeCapacity.startupDisk()?.availableByteCount ?? 200_000_000_000
        let above: [Int64] = [31, 28, 26, 26, 20, 17, 18, 9, 5, 6, 0, -5, 23, 22, 18, 14, 15, 10, 7, 2, 0]
        for (index, gigabytes) in above.enumerated() {
            statistics.recordFreeSpace(
                today + gigabytes * 1_000_000_000,
                now: .now - TimeInterval(above.count - 1 - index) * 86_400
            )
        }
        statistics.recordRemoval(itemCount: 34, byteCount: 28_400_000_000, now: .now - 9 * 86_400)
        return statistics
    }

    /// Lays out moments of the disk map's transitions side by side, since a still image
    /// is the only way to look at an animation from a test.
    @Test(.enabled(if: outputPath != nil))
    func rendersTheMapTransitions() async throws {
        let outputPath = try #require(Self.outputPath)
        let outputURL = URL(filePath: outputPath, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
        _ = NSApplication.shared

        let root = try await DiskScanner().scan(
            url: URL(filePath: Self.scanPath, directoryHint: .isDirectory)
        ) { _ in }
        let firstFolder = root.children.first { $0.canNavigate }
        let folder = try #require(firstFolder)
        let parentMap = SunburstMapAlgorithm.segments(root: root, rootChildren: root.children)
        let folderMap = SunburstMapAlgorithm.segments(root: folder, rootChildren: folder.children)

        let transitions = [
            ("appear", parentMap, SunburstTransition.make(
                fromRootID: nil, segments: [], toRootID: root.id, segments: parentMap, startPhase: 0
            )),
            ("zoom-in", folderMap, SunburstTransition.make(
                fromRootID: root.id, segments: parentMap,
                toRootID: folder.id, segments: folderMap, startPhase: 0
            )),
            ("zoom-out", parentMap, SunburstTransition.make(
                fromRootID: folder.id, segments: folderMap,
                toRootID: root.id, segments: parentMap, startPhase: 0
            ))
        ]
        for (name, segments, transition) in transitions {
            let strip = HStack(spacing: 12) {
                ForEach([0.0, 0.2, 0.4, 0.6, 0.8, 1.0], id: \.self) { progress in
                    SunburstCanvas(
                        segments: segments,
                        highlightedSegment: nil,
                        transition: transition,
                        phase: progress
                    )
                    .frame(width: 300, height: 300)
                }
            }
            .padding(12)
            .background(Color(nsColor: .controlBackgroundColor))
            let window = makeWindow(strip, appearance: .darkAqua, size: NSSize(width: 1884, height: 324))
            try await snapshot(window, to: outputURL.appending(path: "transition-\(name).png"))
        }
    }

    private func makeWindow(
        _ view: some View,
        appearance: NSAppearance.Name,
        size: NSSize = NSSize(width: 1280, height: 820)
    ) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: appearance)
        window.contentView = NSHostingView(rootView: view)
        window.setContentSize(size)
        return window
    }

    private func snapshot(_ window: NSWindow, to url: URL) async throws {
        let view = try #require(window.contentView)
        // Let SwiftUI settle: lazy stacks and split views lay out over several passes.
        for _ in 0..<4 {
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(120))
        }

        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: url)
    }
}
