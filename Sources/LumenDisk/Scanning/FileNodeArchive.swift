import Compression
import Foundation

/// A compact binary form of an index, for keeping scans between launches. A node is a
/// flags byte, its name, its size, its modification time and, for a folder, its
/// children; numbers are variable-length and the whole is compressed.
enum FileNodeArchive {
    enum Failure: Error {
        case malformed
    }

    private static let magic = Array("LMN1".utf8)
    /// The order is part of the format: append, never reorder.
    private static let dependencyKinds: [DependencyKind] = [
        .javaScript, .cocoaPods, .carthage, .swiftPackage, .python, .jvm, .dart,
        .packageManagerCache
    ]

    static func encode(_ root: FileNode) throws -> Data {
        var bytes: [UInt8] = []
        bytes.reserveCapacity((root.indexedFileCount + root.indexedDirectoryCount) * 24)
        write(root.parentPath, to: &bytes)
        write(root, to: &bytes)
        // One call on the whole buffer. `NSData.compressed(using:)` writes the same
        // bytes, but takes several times as long on the tens of megabytes of a scan.
        let capacity = bytes.count + 4_096
        let compressed = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        defer { compressed.deallocate() }
        let count = compression_encode_buffer(compressed, capacity, bytes, bytes.count, nil, COMPRESSION_LZFSE)
        guard count > 0 else {
            return Data(magic) + (try NSData(data: Data(bytes)).compressed(using: .lzfse) as Data)
        }
        var data = Data(magic)
        data.append(compressed, count: count)
        return data
    }

    static func decode(_ data: Data) throws -> FileNode {
        guard data.starts(with: magic) else { throw Failure.malformed }
        let payload = try NSData(data: data.dropFirst(magic.count))
            .decompressed(using: .lzfse) as Data
        return try payload.withUnsafeBytes { buffer in
            var reader = Reader(bytes: buffer.bindMemory(to: UInt8.self))
            let parentPath = try reader.string()
            let node = try reader.node(parentPath: parentPath)
            guard reader.isAtEnd else { throw Failure.malformed }
            return node
        }
    }

    // MARK: - Writing

    private static func write(_ node: FileNode, to bytes: inout [UInt8]) {
        var flags: UInt8 = node.isDirectory ? 1 : 0
        if let kind = node.dependencyKind, let index = dependencyKinds.firstIndex(of: kind) {
            flags |= UInt8(index + 1) << 1
        }
        bytes.append(flags)
        write(node.name, to: &bytes)
        write(UInt64(max(0, node.byteCount)), to: &bytes)
        write(UInt64(max(0, node.lastModified)), to: &bytes)
        if node.isDirectory {
            write(UInt64(node.children.count), to: &bytes)
            for child in node.children {
                write(child, to: &bytes)
            }
        }
    }

    private static func write(_ string: String, to bytes: inout [UInt8]) {
        var string = string
        string.withUTF8 { utf8 in
            write(UInt64(utf8.count), to: &bytes)
            bytes.append(contentsOf: utf8)
        }
    }

    private static func write(_ value: UInt64, to bytes: inout [UInt8]) {
        var value = value
        while value >= 0x80 {
            bytes.append(UInt8(truncatingIfNeeded: value) | 0x80)
            value >>= 7
        }
        bytes.append(UInt8(value))
    }

    // MARK: - Reading

    private struct Reader {
        let bytes: UnsafeBufferPointer<UInt8>
        var offset = 0

        var isAtEnd: Bool {
            offset == bytes.count
        }

        mutating func byte() throws -> UInt8 {
            guard offset < bytes.count else { throw Failure.malformed }
            defer { offset += 1 }
            return bytes[offset]
        }

        mutating func number() throws -> UInt64 {
            var value: UInt64 = 0
            var shift: UInt64 = 0
            while true {
                let next = try byte()
                guard shift < 64 else { throw Failure.malformed }
                value |= UInt64(next & 0x7F) << shift
                if next & 0x80 == 0 { return value }
                shift += 7
            }
        }

        mutating func string() throws -> String {
            let length = try number()
            guard length <= UInt64(bytes.count - offset) else { throw Failure.malformed }
            let end = offset + Int(length)
            defer { offset = end }
            return String(decoding: UnsafeBufferPointer(rebasing: bytes[offset..<end]), as: UTF8.self)
        }

        mutating func node(parentPath: String) throws -> FileNode {
            let flags = try byte()
            let name = try string()
            let byteCount = Int64(clamping: try number())
            let lastModified = Int64(clamping: try number())
            guard flags & 1 == 1 else {
                return .file(
                    parentPath: parentPath,
                    name: name,
                    byteCount: byteCount,
                    lastModified: lastModified
                )
            }

            let kindIndex = Int(flags >> 1)
            guard kindIndex <= FileNodeArchive.dependencyKinds.count else { throw Failure.malformed }
            let kind = kindIndex == 0 ? nil : FileNodeArchive.dependencyKinds[kindIndex - 1]

            let childCount = try number()
            // Every node takes at least four bytes, which bounds a corrupt count.
            guard childCount <= UInt64(bytes.count - offset) / 4 else { throw Failure.malformed }
            // One path string, shared by every child as its parent path.
            let path = FileNode.joinedPath(parentPath, name)
            var children: [FileNode] = []
            children.reserveCapacity(Int(childCount))
            var fileCount = 0
            var directoryCount = 1
            var collapsedCount = kind == nil ? 0 : 1
            for _ in 0..<childCount {
                let child = try node(parentPath: path)
                fileCount += child.indexedFileCount
                directoryCount += child.indexedDirectoryCount
                collapsedCount += child.collapsedDependencyCount
                children.append(child)
            }

            return FileNode(
                parentPath: parentPath,
                name: name,
                byteCount: byteCount,
                lastModified: lastModified,
                isDirectory: true,
                dependencyKind: kind,
                indexedFileCount: fileCount,
                indexedDirectoryCount: directoryCount,
                collapsedDependencyCount: collapsedCount,
                children: children
            )
        }
    }
}
