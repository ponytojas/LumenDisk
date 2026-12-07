import Darwin

/// Tells which files are APFS clones of each other: copies that share their storage,
/// as Finder's Duplicate and `cp -c` make them.
enum CloneIdentity {
    /// A number that files have in common while they are unmodified clones of one
    /// another, or `nil` where the volume has no such thing. A clone gets a number of
    /// its own as soon as it is written to.
    static func read(path: String) -> UInt64? {
        var attributes = attrlist()
        attributes.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        attributes.commonattr = attrgroup_t(ATTR_CMN_RETURNED_ATTRS)
        attributes.forkattr = attrgroup_t(ATTR_CMNEXT_CLONEID)

        // The length, the set of attributes returned, and the identifier.
        var buffer = [UInt8](repeating: 0, count: 32)
        let options = UInt32(FSOPT_ATTR_CMN_EXTENDED | FSOPT_NOFOLLOW)
        guard getattrlist(path, &attributes, &buffer, buffer.count, options) == 0 else { return nil }

        return buffer.withUnsafeBytes { bytes in
            let returned = bytes.loadUnaligned(fromByteOffset: 4, as: attribute_set_t.self)
            guard returned.forkattr & attrgroup_t(ATTR_CMNEXT_CLONEID) != 0 else { return nil }
            let identifier = bytes.loadUnaligned(
                fromByteOffset: 4 + MemoryLayout<attribute_set_t>.size,
                as: UInt64.self
            )
            return identifier == 0 ? nil : identifier
        }
    }
}
