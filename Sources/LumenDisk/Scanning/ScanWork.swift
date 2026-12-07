import Foundation

/// What a scan worker can be handed: a folder to index, or a folder inside a collapsed
/// dependency folder whose contents only need adding up.
enum ScanWork: Sendable {
    case index(NodeBuilder)
    case measure(path: String, into: DependencyBuilder)
}
