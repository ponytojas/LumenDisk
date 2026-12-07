import SwiftUI

/// A path shortened the way people write it, with `~` for the home folder.
struct PathText: View {
    let path: String

    private static let homePath = FileManager.default.homeDirectoryForCurrentUser.path

    var body: some View {
        Text(Self.abbreviated(path))
            .lineLimit(1)
            .truncationMode(.middle)
            .help(path)
    }

    static func abbreviated(_ path: String) -> String {
        if path == homePath { return "~" }
        return path.hasPrefix(homePath + "/") ? "~" + path.dropFirst(homePath.count) : path
    }
}
