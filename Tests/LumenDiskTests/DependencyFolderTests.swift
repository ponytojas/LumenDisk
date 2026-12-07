import Foundation
import Testing
@testable import LumenDisk

struct DependencyFolderTests {
    @Test
    func dependencyFolderIsMeasuredButNotRetained() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let dependencyURL = rootURL.appending(path: "node_modules", directoryHint: .isDirectory)
        let packageURL = dependencyURL.appending(path: "example", directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: packageURL, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 32_768).write(to: packageURL.appending(path: "index.js"))
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let result = try await DiskScanner().scan(url: rootURL) { _ in }
        let dependency = result.children.first { $0.name == "node_modules" }

        #expect(dependency?.dependencyKind == .javaScript)
        #expect(dependency?.children.isEmpty == true)
        #expect(dependency?.byteCount ?? 0 > 0)
        #expect(dependency?.canNavigate == false)
    }

    @Test
    func aDependencyFolderSharedAmongWorkersAddsUpToTheSame() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        // Wide and deep enough for its folders to be handed from worker to worker.
        for package in 0..<40 {
            for level in ["", "lib/", "lib/deep/", "lib/deep/er/"] {
                try folder.write("app/node_modules/package-\(package)/\(level)index.js", bytes: 3_000 + package * 500)
            }
        }
        try folder.write("app/package.json")
        let dependencyURL = folder.url.appending(path: "app/node_modules", directoryHint: .isDirectory)

        let serial = try DependencyFolderSizer().measure(at: dependencyURL)
        for _ in 0..<5 {
            let root = try DiskScanner().scanBlocking(url: folder.url)
            let dependency = try #require(root.descendant(atPath: dependencyURL.path))

            #expect(dependency.byteCount == serial.byteCount)
            #expect(dependency.lastModified == serial.lastModified)
            #expect(dependency.children.isEmpty)
            #expect(root.collapsedDependencyCount == 1)
        }
    }

    @Test
    func ignoredDirectoryDoesNotContributeToDependencySize() throws {
        let dependencyURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
            .appending(path: "node_modules", directoryHint: .isDirectory)
        let ignoredFileURL = dependencyURL
            .appending(path: ".nofollow", directoryHint: .isDirectory)
            .appending(path: "ignored.bin", directoryHint: .notDirectory)

        try FileManager.default.createDirectory(
            at: ignoredFileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 1, count: 4_096).write(to: ignoredFileURL)
        defer {
            try? FileManager.default.removeItem(
                at: dependencyURL.deletingLastPathComponent()
            )
        }

        let initialSize = try DependencyFolderSizer().measure(at: dependencyURL)
        try Data(repeating: 2, count: 1_048_576).write(to: ignoredFileURL)
        let sizeAfterIgnoredContentGrew = try DependencyFolderSizer().measure(
            at: dependencyURL
        )

        #expect(sizeAfterIgnoredContentGrew.byteCount == initialSize.byteCount)
    }

    @Test(arguments: [
        ("node_modules", DependencyKind.javaScript),
        ("Pods", DependencyKind.cocoaPods),
        (".venv", DependencyKind.python),
        (".gradle", DependencyKind.jvm),
        ("ordinary-folder", nil)
    ])
    func classifiesKnownFolderNames(name: String, expectedKind: DependencyKind?) {
        #expect(DependencyKind.classify(directoryName: name) == expectedKind)
    }
}
