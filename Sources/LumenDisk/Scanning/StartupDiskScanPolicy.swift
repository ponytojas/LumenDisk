import Foundation

enum StartupDiskScanPolicy {
    private static let omittedPaths: Set<String> = [
        "/Volumes",
        "/System/Volumes",
        "/dev",
        "/net",
        "/home"
    ]

    static func shouldOmit(_ url: URL, scanRoot: URL) -> Bool {
        shouldOmit(path: url.path, scanRootPath: scanRoot.path)
    }

    static func shouldOmit(path: String, scanRootPath: String) -> Bool {
        scanRootPath == "/" && omittedPaths.contains(path)
    }
}
