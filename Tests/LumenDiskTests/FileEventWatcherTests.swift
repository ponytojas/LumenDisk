import Foundation
import Synchronization
import Testing
@testable import LumenDisk

struct FileEventWatcherTests {
    @Test
    func tellsWhenSomethingChangesBelowTheFolder() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.makeFolder("watched/inner")
        let changeCount = Atomic<Int>(0)
        let watcher = try #require(
            FileEventWatcher(path: "\(folder.path)/watched", latency: 0.1) {
                changeCount.add(1, ordering: .relaxed)
            }
        )

        // macOS starts reporting a moment after the watch begins. The change comes
        // from another program: the watcher leaves out what its own process writes.
        for index in 0..<40 where changeCount.load(ordering: .relaxed) == 0 {
            let touch = Process()
            touch.executableURL = URL(filePath: "/usr/bin/touch")
            touch.arguments = ["\(folder.path)/watched/inner/file-\(index)"]
            try touch.run()
            touch.waitUntilExit()
            try await Task.sleep(for: .milliseconds(250))
        }

        #expect(changeCount.load(ordering: .relaxed) > 0)
        withExtendedLifetime(watcher) {}
    }
}
