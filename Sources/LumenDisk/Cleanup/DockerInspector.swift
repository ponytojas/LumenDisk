import Foundation

/// Asks a running Docker engine how much it could give back.
struct DockerInspector: Sendable {
    struct Usage: Sendable, Equatable {
        let resource: DockerResource
        let reclaimableByteCount: Int64
        let totalCount: Int
    }

    /// Apps that provide a Docker engine. Lumen asks only while one of them is open, so
    /// looking for things to clean never starts a virtual machine.
    static let engineBundleIdentifiers: Set<String> = [
        "com.docker.docker", "dev.kdrag0n.MacVirt", "io.rancherdesktop.app"
    ]

    let executable: URL

    static func locate(homePath: String) -> DockerInspector? {
        let candidates = [
            "/usr/local/bin/docker",
            "/opt/homebrew/bin/docker",
            FileNode.joinedPath(homePath, ".docker/bin/docker"),
            FileNode.joinedPath(homePath, ".orbstack/bin/docker"),
            FileNode.joinedPath(homePath, ".rd/bin/docker")
        ]
        return candidates.first(where: FileManager.default.isExecutableFile(atPath:))
            .map { DockerInspector(executable: URL(filePath: $0)) }
    }

    /// What Docker counts as reclaimable, or `nil` when the engine did not answer.
    func usage() -> [Usage]? {
        guard let output = ProcessRunner.run(
            executable,
            arguments: ["system", "df", "--format", "{{json .}}"],
            timeout: 10
        ), output.status == 0
        else { return nil }
        return Self.parseUsage(String(decoding: output.standardOutput, as: UTF8.self))
    }

    func prune(_ resource: DockerResource) -> Bool {
        ProcessRunner.run(executable, arguments: resource.pruneArguments, timeout: 300)?.status == 0
    }

    /// Reads the lines `docker system df --format '{{json .}}'` prints, one object each.
    static func parseUsage(_ output: String) -> [Usage] {
        struct Row: Decodable {
            let type: String
            let reclaimable: String
            let totalCount: String

            enum CodingKeys: String, CodingKey {
                case type = "Type"
                case reclaimable = "Reclaimable"
                case totalCount = "TotalCount"
            }
        }

        return output.split(whereSeparator: \.isNewline).compactMap { line in
            guard let row = try? JSONDecoder().decode(Row.self, from: Data(line.utf8)),
                  let resource = DockerResource.allCases.first(where: { $0.reportedType == row.type }),
                  let byteCount = parseByteCount(row.reclaimable)
            else { return nil }
            return Usage(
                resource: resource,
                reclaimableByteCount: byteCount,
                totalCount: Int(row.totalCount) ?? 0
            )
        }
    }

    /// Reads a size as Docker prints it, such as "506.6MB (35%)" or "0B". Docker uses
    /// decimal units.
    static func parseByteCount(_ text: String) -> Int64? {
        guard let token = text.split(separator: " ").first else { return nil }
        let units: [(suffix: String, factor: Double)] = [
            ("TB", 1e12), ("GB", 1e9), ("MB", 1e6), ("kB", 1e3), ("KB", 1e3), ("B", 1)
        ]
        for unit in units where token.hasSuffix(unit.suffix) {
            guard let value = Double(token.dropLast(unit.suffix.count)), value >= 0
            else { return nil }
            return Int64((value * unit.factor).rounded())
        }
        return nil
    }
}
