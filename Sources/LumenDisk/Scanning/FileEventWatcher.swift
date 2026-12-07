import CoreServices
import Foundation

/// Tells when something changes below a folder, while it is alive.
///
/// It says only that something changed, a few seconds after the first change of a
/// burst. What changed is read from the history, as an update does.
final class FileEventWatcher {
    private let stream: FSEventStreamRef
    private let queue = DispatchQueue(label: "app.lumendisk.file-watch")
    private let handler: Handler

    /// Returns `nil` when macOS will not watch the folder.
    init?(path: String, latency: TimeInterval = 3, onChange: @escaping @Sendable () -> Void) {
        let handler = Handler(onChange: onChange)
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(handler).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        // The app's own writes, such as saving a scan, are not news.
        let flags = kFSEventStreamCreateFlagIgnoreSelf
        guard let stream = FSEventStreamCreate(
            nil,
            { _, info, count, _, _, _ in
                guard let info, count > 0 else { return }
                Unmanaged<Handler>.fromOpaque(info).takeUnretainedValue().onChange()
            },
            &context,
            [path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            latency,
            FSEventStreamCreateFlags(flags)
        ) else { return nil }

        self.stream = stream
        self.handler = handler
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        // A callback may be running; the handler must outlive it.
        queue.sync {}
    }

    private final class Handler: Sendable {
        let onChange: @Sendable () -> Void

        init(onChange: @escaping @Sendable () -> Void) {
            self.onChange = onChange
        }
    }
}
