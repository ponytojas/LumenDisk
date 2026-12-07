import Darwin
import Foundation
import Synchronization

struct DiskScanner: Sendable {
    /// Indexes the folder at `url`. Cancelling the calling task stops the scan.
    func scan(
        url: URL,
        progress: @escaping @Sendable (ScanProgress) -> Void
    ) async throws -> FileNode {
        try Task.checkCancellation()
        let run = try ScanRun(url: url, reportProgress: progress)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                // Blocking filesystem calls stay on Dispatch threads so they never
                // occupy Swift's cooperative pool.
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(with: Result { try run.execute() })
                }
            }
        } onCancel: {
            run.queue.cancel()
        }
    }
}

extension DiskScanner {
    /// The same scan for callers that already run on a thread of their own, such as an
    /// update that re-reads one new folder. It cannot be cancelled.
    func scanBlocking(url: URL) throws -> FileNode {
        try ScanRun(url: url, reportProgress: { _ in }).execute()
    }
}

private final class ScanRun: Sendable {
    let url: URL
    let rootPath: String
    let rootDevice: dev_t
    let queue = ScanWorkQueue()
    let hardLinks = HardLinkRegistry()
    let reportProgress: @Sendable (ScanProgress) -> Void
    private let root: NodeBuilder
    private let progress = Mutex(ScanProgress(directoryCount: 1))
    private let rootIsUnreadable = Atomic<Bool>(false)

    init(url: URL, reportProgress: @escaping @Sendable (ScanProgress) -> Void) throws {
        let rootPath = url.path
        var metadata = stat()
        guard stat(rootPath, &metadata) == 0, metadata.st_mode & S_IFMT == S_IFDIR else {
            throw ScanFailure.cannotEnumerate(url)
        }

        let (parentPath, name) = FileNode.splitPath(rootPath)
        self.url = url
        self.rootPath = rootPath
        self.rootDevice = metadata.st_dev
        self.reportProgress = reportProgress
        self.root = NodeBuilder(
            parentPath: parentPath,
            name: name,
            ownByteCount: allocatedByteCount(metadata),
            ownLastModified: Int64(metadata.st_mtimespec.tv_sec)
        )
    }

    func execute() throws -> FileNode {
        queue.offer(.index(root))
        // Dedicated threads rather than a Dispatch pool: the workers spend most of their
        // time blocked in the kernel, so more of them than there are cores still helps.
        let workers = DispatchGroup()
        for _ in 0..<workerCount {
            workers.enter()
            let thread = Thread {
                // A reader holds the buffer the kernel fills, so each worker has its own.
                let reader = DirectoryReader()
                while let work = self.queue.next() {
                    self.scan(work, reader: reader)
                    self.queue.finishedDirectory()
                }
                workers.leave()
            }
            thread.qualityOfService = .userInitiated
            thread.start()
        }
        workers.wait()

        if queue.isCancelled { throw CancellationError() }
        if rootIsUnreadable.load(ordering: .relaxed) {
            throw ScanFailure.cannotEnumerate(url)
        }

        let node = root.makeNode()
        var finalProgress = progress.withLock { $0 }
        finalProgress.currentPath = rootPath
        finalProgress.discoveredBytes = node.byteCount
        finalProgress.fileCount = node.indexedFileCount
        finalProgress.directoryCount = node.indexedDirectoryCount
        finalProgress.collapsedDependencyCount = node.collapsedDependencyCount
        reportProgress(finalProgress)
        return node
    }

    private var workerCount: Int {
        // Measured on a 2.6M-file home folder: throughput grows up to one worker per
        // core and is flat beyond that.
        let defaultCount = min(16, max(2, ProcessInfo.processInfo.activeProcessorCount))
        return ProcessInfo.processInfo.environment["LUMEN_SCAN_WORKERS"]
            .flatMap(Int.init)
            .map { min(64, max(1, $0)) }
            ?? defaultCount
    }

    /// Walks the tree below `first` depth-first, handing folders to idle workers on
    /// the way.
    private func scan(_ first: ScanWork, reader: DirectoryReader) {
        var stack = [first]
        var pending = ScanProgress()
        var pendingEntryCount = 0
        var lastPath = rootPath
        // Reused for every directory. What a builder keeps is a copy of exactly the
        // size needed: an array grown by appending can hold twice what it uses, and
        // there are millions of entries.
        var leaves: [FileNode] = []
        var subdirectories: [NodeBuilder] = []
        var dependencies: [DependencyBuilder] = []

        while let work = stack.popLast() {
            if queue.isCancelled { return }
            // The oldest folders waiting here are the nearest to the root, and so the
            // largest pieces of work to give away.
            while stack.count > 1, queue.wantsWork {
                queue.offer(stack.removeFirst())
            }
            if pendingEntryCount >= 4_096 {
                flush(&pending, currentPath: lastPath)
                pendingEntryCount = 0
            }

            let directory: NodeBuilder
            switch work {
            case let .index(builder):
                directory = builder
            case let .measure(path, dependency):
                pendingEntryCount += measure(
                    path,
                    into: dependency,
                    reader: reader,
                    stack: &stack,
                    pending: &pending
                )
                lastPath = path
                continue
            }

            leaves.removeAll(keepingCapacity: true)
            subdirectories.removeAll(keepingCapacity: true)
            dependencies.removeAll(keepingCapacity: true)
            let path = directory.path
            lastPath = path

            let wasRead = reader.read(path: path) { entry in
                pendingEntryCount += 1
                if entry.isUnreadable {
                    pending.inaccessibleCount += 1
                    return
                }

                switch entry.kind {
                case .directory:
                    // Other volumes mounted inside the tree (disk images, network
                    // shares, simulator runtimes) are separate disks, not part of
                    // this one.
                    if entry.isMountPoint
                        || ScanExclusionPolicy.shouldOmitDirectory(named: entry.name)
                        || StartupDiskScanPolicy.shouldOmit(
                            path: FileNode.joinedPath(path, entry.name),
                            scanRootPath: rootPath
                        ) {
                        return
                    }
                    pending.directoryCount += 1

                    if let kind = DependencyKind.classify(directoryName: entry.name) {
                        // Measured, not indexed: its size is all the index keeps.
                        pending.collapsedDependencyCount += 1
                        pending.discoveredBytes += entry.allocatedByteCount
                        dependencies.append(
                            DependencyBuilder(
                                parentPath: path,
                                name: entry.name,
                                kind: kind,
                                ownByteCount: entry.allocatedByteCount
                            )
                        )
                    } else {
                        subdirectories.append(
                            NodeBuilder(
                                parentPath: path,
                                name: entry.name,
                                ownByteCount: entry.allocatedByteCount,
                                ownLastModified: entry.lastModified
                            )
                        )
                    }

                case .symbolicLink:
                    break

                case .file:
                    let byteCount = hardLinks.uniqueAllocatedByteCount(of: entry)
                    leaves.append(
                        FileNode.file(
                            parentPath: path,
                            name: entry.name,
                            byteCount: byteCount,
                            // Finder rewrites .DS_Store just by browsing, which is
                            // not activity.
                            lastModified: entry.name == ".DS_Store" ? 0 : entry.lastModified
                        )
                    )
                    pending.fileCount += 1
                    pending.discoveredBytes += byteCount
                }
            }
            if !wasRead {
                recordUnreadable(directory)
            }

            // Set before any folder is given away: from then on another worker may be
            // filling it.
            directory.leaves = Array(exactly: leaves)
            directory.directories = Array(exactly: subdirectories)
            directory.dependencies = Array(exactly: dependencies)
            for dependency in dependencies {
                hand(.measure(path: dependency.path, into: dependency), stack: &stack)
            }
            for subdirectory in subdirectories {
                hand(.index(subdirectory), stack: &stack)
            }
        }

        flush(&pending, currentPath: lastPath)
    }

    /// Gives a folder to an idle worker, or keeps it for this one.
    private func hand(_ work: ScanWork, stack: inout [ScanWork]) {
        if queue.wantsWork {
            queue.offer(work)
        } else {
            stack.append(work)
        }
    }

    /// Adds up one folder inside a dependency folder, and returns how many entries it
    /// had. Half the folders of a home folder are in one, so they are shared out like
    /// the folders that are indexed.
    private func measure(
        _ path: String,
        into dependency: DependencyBuilder,
        reader: DirectoryReader,
        stack: inout [ScanWork],
        pending: inout ScanProgress
    ) -> Int {
        var byteCount: Int64 = 0
        var lastModified: Int64 = 0
        var inaccessibleCount = 0
        var entryCount = 0
        var subdirectoryPaths: [String] = []

        let wasRead = reader.read(path: path) { entry in
            entryCount += 1
            if entry.isUnreadable {
                inaccessibleCount += 1
                return
            }
            switch entry.kind {
            case .directory:
                // Another volume mounted inside is not part of the folder.
                if entry.isMountPoint || ScanExclusionPolicy.shouldOmitDirectory(named: entry.name) {
                    return
                }
                byteCount += entry.allocatedByteCount
                subdirectoryPaths.append(FileNode.joinedPath(path, entry.name))
            case .symbolicLink:
                break
            case .file:
                byteCount += hardLinks.uniqueAllocatedByteCount(of: entry)
                lastModified = max(lastModified, entry.lastModified)
            }
        }
        if !wasRead {
            inaccessibleCount += 1
        }

        dependency.add(byteCount: byteCount, lastModified: lastModified)
        pending.discoveredBytes += byteCount
        pending.inaccessibleCount += inaccessibleCount
        for subdirectoryPath in subdirectoryPaths {
            hand(.measure(path: subdirectoryPath, into: dependency), stack: &stack)
        }
        return entryCount
    }

    private func flush(_ pending: inout ScanProgress, currentPath: String) {
        let delta = pending
        pending = ScanProgress()
        let snapshot = progress.withLock { progress in
            progress.add(delta)
            progress.currentPath = currentPath
            return progress
        }
        reportProgress(snapshot)
    }

    private func recordUnreadable(_ directory: NodeBuilder) {
        if directory === root {
            rootIsUnreadable.store(true, ordering: .relaxed)
        }
        var delta = ScanProgress(inaccessibleCount: 1)
        flush(&delta, currentPath: directory.path)
    }
}

private extension Array {
    /// A copy with no room to spare.
    init(exactly elements: [Element]) {
        self.init()
        reserveCapacity(elements.count)
        append(contentsOf: elements)
    }
}

private func allocatedByteCount(_ metadata: stat) -> Int64 {
    max(0, Int64(metadata.st_blocks) * 512)
}
