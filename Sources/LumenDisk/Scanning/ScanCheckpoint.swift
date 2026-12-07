import CoreServices
import Darwin

/// A point in the filesystem's change history. A scan taken at a checkpoint can later
/// be brought up to date by asking what changed since.
struct ScanCheckpoint: Codable, Equatable, Sendable {
    let eventID: UInt64
    /// Identifies the history the event belongs to. It changes when macOS discards the
    /// history, after which the checkpoint means nothing.
    let volumeUUID: String

    static func current(forPath path: String) -> ScanCheckpoint? {
        guard let volumeUUID = volumeUUID(forPath: path) else { return nil }
        return ScanCheckpoint(eventID: FSEventsGetCurrentEventId(), volumeUUID: volumeUUID)
    }

    static func volumeUUID(forPath path: String) -> String? {
        var metadata = stat()
        guard stat(path, &metadata) == 0 else { return nil }
        if let uuid = FSEventsCopyUUIDForDevice(metadata.st_dev) {
            return CFUUIDCreateString(nil, uuid) as String
        }
        // The sealed system volume keeps no history; what changes lives beside it.
        return path == "/" ? volumeUUID(forPath: "/System/Volumes/Data") : nil
    }

    /// Whether the history this checkpoint belongs to still exists.
    func isValid(forPath path: String) -> Bool {
        Self.volumeUUID(forPath: path) == volumeUUID
    }
}
