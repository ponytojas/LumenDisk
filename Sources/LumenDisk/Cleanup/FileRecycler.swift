import AppKit

/// Moves items to the Bin, where they can be put back. Everything a scan or a list row
/// removes goes through here; `CleanupRemover` handles what cannot go to the Bin.
enum FileRecycler {
    static func moveToBin(_ url: URL) async throws {
        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Void, Error>) in
            NSWorkspace.shared.recycle([url]) { recycledURLs, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if recycledURLs[url] != nil {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: CocoaError(.fileWriteUnknown))
                }
            }
        }
    }
}
