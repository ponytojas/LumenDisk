import Foundation

struct SunburstSegment: Identifiable, Sendable {
    let id: String
    let title: String
    let byteCount: Int64
    let node: FileNode?
    let startDegrees: Double
    let endDegrees: Double
    let depth: Int
    let ancestorIDs: [String]
    let rootBranchID: String
    let colorIndex: Int
    let siblingIndex: Int

    var fraction: Double {
        max(0, endDegrees - startDegrees) / 360
    }

    var middleDegrees: Double {
        (startDegrees + endDegrees) / 2
    }

    var sweepDegrees: Double {
        max(0, endDegrees - startDegrees)
    }

    var isAggregate: Bool {
        node == nil
    }

    func isRelated(to other: SunburstSegment) -> Bool {
        id == other.id
            || ancestorIDs.contains(other.id)
            || other.ancestorIDs.contains(id)
    }
}
