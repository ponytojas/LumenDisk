import Darwin

/// One entry of a directory, with the metadata a scan needs of it.
struct DirectoryEntry {
    enum Kind {
        case directory
        case symbolicLink
        /// Regular files, and the rarer things that also occupy an inode.
        case file
    }

    var name = ""
    var kind = Kind.file
    var allocatedByteCount: Int64 = 0
    /// Seconds since 1970.
    var lastModified: Int64 = 0
    var device: dev_t = 0
    var fileID: UInt64 = 0
    var linkCount: UInt32 = 1
    /// Another volume is mounted on this directory.
    var isMountPoint = false
    /// The entry exists, but its metadata could not be read.
    var isUnreadable = false
}
