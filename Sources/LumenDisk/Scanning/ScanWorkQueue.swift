import Foundation
import Synchronization

/// Hands folders between scan workers. A worker that meets a folder while another
/// worker is waiting queues it instead of descending, so every worker stays busy
/// however unevenly the tree is shaped.
final class ScanWorkQueue: @unchecked Sendable {
    private let condition = NSCondition()
    private var pending: [ScanWork] = []
    private var busyWorkerCount = 0
    private var waitingWorkerCount = 0
    private let hasWaitingWorker = Atomic<Bool>(false)
    private let cancelled = Atomic<Bool>(false)

    /// Cheap enough to check for every directory; a stale answer only delays a handoff.
    var wantsWork: Bool {
        hasWaitingWorker.load(ordering: .relaxed)
    }

    var isCancelled: Bool {
        cancelled.load(ordering: .relaxed)
    }

    func offer(_ work: ScanWork) {
        condition.lock()
        pending.append(work)
        updateWaitingFlag()
        condition.signal()
        condition.unlock()
    }

    /// Blocks until there is a folder to read. Returns `nil` once the scan is cancelled
    /// or every worker is idle with nothing left to read.
    func next() -> ScanWork? {
        condition.lock()
        defer { condition.unlock() }

        while true {
            if isCancelled { return nil }
            if let work = pending.popLast() {
                busyWorkerCount += 1
                updateWaitingFlag()
                return work
            }
            if busyWorkerCount == 0 {
                condition.broadcast()
                return nil
            }
            waitingWorkerCount += 1
            updateWaitingFlag()
            condition.wait()
            waitingWorkerCount -= 1
            updateWaitingFlag()
        }
    }

    func finishedDirectory() {
        condition.lock()
        busyWorkerCount -= 1
        if busyWorkerCount == 0 && pending.isEmpty {
            condition.broadcast()
        }
        condition.unlock()
    }

    func cancel() {
        cancelled.store(true, ordering: .relaxed)
        condition.lock()
        condition.broadcast()
        condition.unlock()
    }

    private func updateWaitingFlag() {
        hasWaitingWorker.store(waitingWorkerCount > pending.count, ordering: .relaxed)
    }
}
