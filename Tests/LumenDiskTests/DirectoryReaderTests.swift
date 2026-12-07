import Darwin
import Foundation
import Testing
@testable import LumenDisk

struct DirectoryReaderTests {
    @Test
    func listsEveryEntryWithWhatLstatSaysOfIt() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.makeFolder("sub/deeper")
        try Data(repeating: 7, count: 300_000).write(to: folder.url.appending(path: "big.bin"))
        try Data().write(to: folder.url.appending(path: "empty"))
        try FileManager.default.linkItem(
            at: folder.url.appending(path: "big.bin"),
            to: folder.url.appending(path: "second-name.bin")
        )
        try FileManager.default.createSymbolicLink(
            atPath: "\(folder.path)/link",
            withDestinationPath: "\(folder.path)/sub"
        )

        var entries: [String: DirectoryEntry] = [:]
        #expect(DirectoryReader().read(path: folder.path) { entries[$0.name] = $0 })

        #expect(entries.keys.sorted() == ["big.bin", "empty", "link", "second-name.bin", "sub"])
        #expect(entries["sub"]?.kind == .directory)
        #expect(entries["link"]?.kind == .symbolicLink)
        #expect(entries["big.bin"]?.kind == .file)
        #expect(entries["big.bin"]?.linkCount == 2)
        #expect(entries["big.bin"]?.fileID == entries["second-name.bin"]?.fileID)
        #expect(entries["empty"]?.linkCount == 1)
        #expect(entries.values.allSatisfy { !$0.isUnreadable && !$0.isMountPoint })

        for (name, entry) in entries where entry.kind == .file {
            var metadata = stat()
            try #require(lstat("\(folder.path)/\(name)", &metadata) == 0)
            #expect(entry.allocatedByteCount == Int64(metadata.st_blocks) * 512)
            #expect(entry.lastModified == Int64(metadata.st_mtimespec.tv_sec))
            #expect(entry.fileID == UInt64(metadata.st_ino))
        }
    }

    @Test
    func readsFoldersTooLargeForOneCall() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        // Long names, so the entries need more than one buffer.
        let prefix = String(repeating: "n", count: 200)
        for index in 0..<2_000 {
            try Data().write(to: folder.url.appending(path: "\(prefix)-\(index)"))
        }

        var names: Set<String> = []
        #expect(DirectoryReader().read(path: folder.path) { names.insert($0.name) })
        #expect(names.count == 2_000)
    }

    @Test
    func saysWhenAFolderCannotBeRead() {
        var count = 0
        #expect(!DirectoryReader().read(path: "/nowhere/\(UUID().uuidString)") { _ in count += 1 })
        #expect(count == 0)
    }
}
