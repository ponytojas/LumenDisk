import CoreServices
import Foundation

/// Asks macOS which folders changed since a checkpoint.
enum FileEventHistory {
    struct Change: Sendable, Equatable {
        /// A folder in which something was added, removed, or modified.
        let path: String
        /// macOS lost track of the details: everything below the folder may have changed.
        let isRecursive: Bool
    }

    /// The folders under `rootPath` that changed since `checkpoint`, or `nil` when the
    /// history cannot say and only a full scan will do. Blocks until macOS has replayed
    /// the history.
    static func changes(
        under rootPath: String,
        since checkpoint: ScanCheckpoint,
        timeout: TimeInterval = 120
    ) -> [Change]? {
        guard checkpoint.isValid(forPath: rootPath) else { return nil }

        let collector = Collector()
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(collector).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        guard let stream = FSEventStreamCreate(
            nil,
            { _, info, count, paths, flags, _ in
                guard let info else { return }
                let collector = Unmanaged<Collector>.fromOpaque(info).takeUnretainedValue()
                let paths = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
                for index in 0..<count {
                    collector.receive(path: String(cString: paths[index]), flags: flags[index])
                }
            },
            &context,
            [rootPath] as CFArray,
            checkpoint.eventID,
            0,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone)
        ) else { return nil }

        let queue = DispatchQueue(label: "app.lumendisk.file-events")
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
        let finished = collector.historyDone.wait(timeout: .now() + timeout) == .success
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        // Callbacks ran on the queue; once it is drained the collector is ours alone.
        return queue.sync {
            finished && !collector.isUnreliable ? collector.changes : nil
        }
    }

    private final class Collector {
        var changes: [Change] = []
        var isUnreliable = false
        let historyDone = DispatchSemaphore(value: 0)
        private var isDone = false

        func receive(path: String, flags: FSEventStreamEventFlags) {
            guard !isDone else { return }
            if flags & FSEventStreamEventFlags(kFSEventStreamEventFlagHistoryDone) != 0 {
                isDone = true
                historyDone.signal()
                return
            }
            let unreliable = kFSEventStreamEventFlagEventIdsWrapped | kFSEventStreamEventFlagRootChanged
            if flags & FSEventStreamEventFlags(unreliable) != 0 {
                isUnreliable = true
                return
            }
            let volumeEvents = kFSEventStreamEventFlagMount | kFSEventStreamEventFlagUnmount
            guard flags & FSEventStreamEventFlags(volumeEvents) == 0 else { return }

            let isRecursive = flags & FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs) != 0
            var path = path
            while path.count > 1, path.hasSuffix("/") {
                path.removeLast()
            }
            changes.append(Change(path: path, isRecursive: isRecursive))
        }
    }
}
