import Darwin

/// Lists directories with `getattrlistbulk`, which returns the metadata of every entry
/// it can fit in a buffer per call, where `readdir` and `lstat` take a call per entry.
///
/// A reader owns its buffer, so each thread that lists directories needs its own.
final class DirectoryReader {
    private static let bufferSize = 256 * 1_024

    private let buffer = UnsafeMutableRawPointer.allocate(byteCount: bufferSize, alignment: 16)
    private var attributes: attrlist = {
        var attributes = attrlist()
        attributes.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        attributes.commonattr = attrgroup_t(ATTR_CMN_RETURNED_ATTRS)
            | attrgroup_t(ATTR_CMN_ERROR)
            | attrgroup_t(ATTR_CMN_NAME)
            | attrgroup_t(ATTR_CMN_DEVID)
            | attrgroup_t(ATTR_CMN_OBJTYPE)
            | attrgroup_t(ATTR_CMN_MODTIME)
            | attrgroup_t(ATTR_CMN_FILEID)
        attributes.dirattr = attrgroup_t(ATTR_DIR_MOUNTSTATUS) | attrgroup_t(ATTR_DIR_ALLOCSIZE)
        attributes.fileattr = attrgroup_t(ATTR_FILE_LINKCOUNT) | attrgroup_t(ATTR_FILE_ALLOCSIZE)
        return attributes
    }()

    deinit {
        buffer.deallocate()
    }

    /// Calls `body` with each entry of the directory at `path`, in no particular order.
    /// Returns `false` when the directory could not be read to its end; the entries
    /// read until then have still been passed on.
    @discardableResult
    func read(path: String, body: (DirectoryEntry) -> Void) -> Bool {
        let descriptor = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }

        while true {
            let count = getattrlistbulk(descriptor, &attributes, buffer, Self.bufferSize, 0)
            if count == 0 { return true }
            if count < 0 {
                if errno == EINTR { continue }
                return false
            }

            var entry = UnsafeRawPointer(buffer)
            for _ in 0..<count {
                body(Self.parse(entry))
                entry += Int(entry.loadUnaligned(as: UInt32.self))
            }
        }
    }

    /// The attributes follow the entry's length in a fixed order: the set of those
    /// present, the error, then each group by ascending bit. Only those the set names
    /// are there.
    private static func parse(_ start: UnsafeRawPointer) -> DirectoryEntry {
        var entry = DirectoryEntry()
        var field = start + MemoryLayout<UInt32>.size

        let returned = field.loadUnaligned(as: attribute_set_t.self)
        field += MemoryLayout<attribute_set_t>.size

        if returned.commonattr & attrgroup_t(ATTR_CMN_ERROR) != 0 {
            entry.isUnreadable = field.loadUnaligned(as: UInt32.self) != 0
            field += MemoryLayout<UInt32>.size
        }
        if returned.commonattr & attrgroup_t(ATTR_CMN_NAME) != 0 {
            // A reference: where the name is, counted from the reference itself.
            let reference = field.loadUnaligned(as: attrreference_t.self)
            entry.name = String(cString: (field + Int(reference.attr_dataoffset)).assumingMemoryBound(to: CChar.self))
            field += MemoryLayout<attrreference_t>.size
        }
        if returned.commonattr & attrgroup_t(ATTR_CMN_DEVID) != 0 {
            entry.device = field.loadUnaligned(as: dev_t.self)
            field += MemoryLayout<dev_t>.size
        }
        if returned.commonattr & attrgroup_t(ATTR_CMN_OBJTYPE) != 0 {
            switch field.loadUnaligned(as: fsobj_type_t.self) {
            case VDIR.rawValue:
                entry.kind = .directory
            case VLNK.rawValue:
                entry.kind = .symbolicLink
            default:
                entry.kind = .file
            }
            field += MemoryLayout<fsobj_type_t>.size
        }
        if returned.commonattr & attrgroup_t(ATTR_CMN_MODTIME) != 0 {
            entry.lastModified = Int64(field.loadUnaligned(as: timespec.self).tv_sec)
            field += MemoryLayout<timespec>.size
        }
        if returned.commonattr & attrgroup_t(ATTR_CMN_FILEID) != 0 {
            entry.fileID = field.loadUnaligned(as: UInt64.self)
            field += MemoryLayout<UInt64>.size
        }

        if returned.dirattr & attrgroup_t(ATTR_DIR_MOUNTSTATUS) != 0 {
            entry.isMountPoint = field.loadUnaligned(as: UInt32.self) & UInt32(DIR_MNTSTATUS_MNTPOINT) != 0
            field += MemoryLayout<UInt32>.size
        }
        if returned.dirattr & attrgroup_t(ATTR_DIR_ALLOCSIZE) != 0 {
            entry.allocatedByteCount = max(0, field.loadUnaligned(as: off_t.self))
            field += MemoryLayout<off_t>.size
        }

        if returned.fileattr & attrgroup_t(ATTR_FILE_LINKCOUNT) != 0 {
            entry.linkCount = field.loadUnaligned(as: UInt32.self)
            field += MemoryLayout<UInt32>.size
        }
        if returned.fileattr & attrgroup_t(ATTR_FILE_ALLOCSIZE) != 0 {
            entry.allocatedByteCount = max(0, field.loadUnaligned(as: off_t.self))
        }
        return entry
    }
}
