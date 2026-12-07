import Darwin
import Foundation
import Testing

/// A folder that exists for one test, with symbolic links in its path resolved, since
/// macOS reports changes and Git records paths that way.
struct TemporaryFolder {
    let url: URL

    var path: String {
        url.path
    }

    init(named name: String = "lumen") throws {
        let temporaryURL = FileManager.default.temporaryDirectory
            .appending(path: "\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporaryURL, withIntermediateDirectories: true)
        let resolved = try #require(realpath(temporaryURL.path, nil))
        defer { free(resolved) }
        url = URL(filePath: String(cString: resolved), directoryHint: .isDirectory)
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }

    @discardableResult
    func makeFolder(_ relativePath: String) throws -> URL {
        let folder = url.appending(path: relativePath, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @discardableResult
    func write(_ relativePath: String, bytes: Int = 1) throws -> URL {
        let file = url.appending(path: relativePath)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 120, count: bytes).write(to: file)
        return file
    }

    func delete(_ relativePath: String) throws {
        try FileManager.default.removeItem(at: url.appending(path: relativePath))
    }
}
