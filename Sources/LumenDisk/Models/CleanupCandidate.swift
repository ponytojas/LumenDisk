import Foundation

/// Something the user may want to remove. Lumen only ever suggests; nothing is removed
/// without an explicit selection and confirmation.
struct CleanupCandidate: Identifiable, Sendable {
    /// How a candidate goes away. Everything except `moveToBin` cannot be undone, so
    /// those candidates are never selected by default.
    enum Removal: Hashable, Sendable {
        case moveToBin
        /// Deletes what the Bin holds.
        case emptyBin
        case deleteSimulator(udid: String)
        case pruneDocker(DockerResource)
        /// A Time Machine local snapshot, named by its date stamp.
        case deleteSnapshot(date: String)
        case deleteBranch(repository: String, name: String)
    }

    let id: String
    /// The item on disk, or for removals that are not a folder, the place they belong to.
    let path: String
    let category: CleanupCategory
    var title: String
    /// Where it is or what it belongs to, shown under the title.
    var detail: String
    /// An optional second line, such as a worktree's last commit.
    var secondaryDetail: String?
    /// Rows with the same group are listed together under it, such as a repository.
    var group: String?
    /// Space it takes, or 0 when that cannot be known, as for a branch or a snapshot.
    let byteCount: Int64
    /// Newest modification time inside it, in seconds since 1970, or 0 when unknown.
    let lastModified: Int64
    /// Selected by default. Only set when Lumen could establish the item is recreated
    /// automatically and has not been used recently.
    let isRecommended: Bool
    var notes: [CleanupNote]
    let removal: Removal
    /// Paths that go to the Bin along with the item, such as the record a repository
    /// keeps of a worktree.
    var companionPaths: [String] = []

    init(
        id: String? = nil,
        path: String,
        category: CleanupCategory,
        title: String,
        detail: String,
        secondaryDetail: String? = nil,
        group: String? = nil,
        byteCount: Int64,
        lastModified: Int64,
        isRecommended: Bool,
        notes: [CleanupNote] = [],
        removal: Removal = .moveToBin
    ) {
        self.id = id ?? path
        self.path = path
        self.category = category
        self.title = title
        self.detail = detail
        self.secondaryDetail = secondaryDetail
        self.group = group
        self.byteCount = byteCount
        self.lastModified = lastModified
        // What cannot be undone is the user's call, every time.
        self.isRecommended = isRecommended && removal == .moveToBin
        self.notes = notes
        self.removal = removal
    }

    var url: URL {
        URL(filePath: path)
    }

    /// Whether `path` is the thing itself, worth showing in Finder.
    var hasLocation: Bool {
        switch removal {
        case .moveToBin, .emptyBin, .deleteSimulator, .deleteBranch:
            true
        case .pruneDocker, .deleteSnapshot:
            false
        }
    }

    var lastModifiedDate: Date? {
        lastModified > 0 ? Date(timeIntervalSince1970: TimeInterval(lastModified)) : nil
    }

    /// Whether `other` is a folder inside this one, and so goes with it.
    func contains(_ other: CleanupCandidate) -> Bool {
        removal == .moveToBin && other.removal == .moveToBin && other.path.hasPrefix(path + "/")
    }
}
