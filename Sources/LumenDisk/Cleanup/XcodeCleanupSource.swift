import Foundation

/// What Xcode leaves behind that is not a cache: support files for devices it has
/// seen, simulators whose runtime is gone, and archives.
struct XcodeCleanupSource: Sendable {
    struct Simulator: Sendable, Equatable {
        let udid: String
        let name: String
        /// Such as "iOS 17.4".
        let runtime: String
        let devicePath: String
    }

    static let minimumByteCount: Int64 = 1_048_576
    private static let deviceSupportFolders = [
        "iOS DeviceSupport", "watchOS DeviceSupport", "tvOS DeviceSupport", "visionOS DeviceSupport"
    ]

    let homePath: String

    func candidates() -> [CleanupCandidate] {
        deviceSupportCandidates() + archiveCandidates() + simulatorCandidates()
    }

    // MARK: - Device support

    func deviceSupportCandidates() -> [CleanupCandidate] {
        Self.deviceSupportFolders.flatMap { folder -> [CleanupCandidate] in
            let folderPath = FileNode.joinedPath(xcodePath, folder)
            let names = visibleNames(in: folderPath)
            let newest = Self.newestDeviceSupport(among: names)

            return names.compactMap { name in
                let path = FileNode.joinedPath(folderPath, name)
                guard let measurement = DiskMeasurement.measure(path: path),
                      measurement.byteCount >= Self.minimumByteCount
                else { return nil }
                let isNewest = name == newest
                return CleanupCandidate(
                    path: path,
                    category: .xcode,
                    title: name,
                    detail: String(localized: "\(folder) · copied again when a device with this system connects"),
                    byteCount: measurement.byteCount,
                    lastModified: measurement.lastModified,
                    isRecommended: !isNewest,
                    notes: isNewest
                        ? [.neutral(String(localized: "Newest"), String(localized: "The most recent system Xcode has support files for."))]
                        : []
                )
            }
        }
    }

    /// The folder for the highest system version. Names look like "17.4 (21E219)" or
    /// "iPhone15,2 17.4 (21E219)".
    static func newestDeviceSupport(among names: [String]) -> String? {
        names.max { version(in: $0).lexicographicallyPrecedes(version(in: $1)) }
    }

    static func version(in name: String) -> [Int] {
        for token in name.split(separator: " ") {
            let parts = token.split(separator: ".", omittingEmptySubsequences: false)
            let numbers = parts.compactMap { Int($0) }
            if !numbers.isEmpty, numbers.count == parts.count { return numbers }
        }
        return []
    }

    // MARK: - Archives

    func archiveCandidates() -> [CleanupCandidate] {
        let archivesPath = FileNode.joinedPath(xcodePath, "Archives")
        return visibleNames(in: archivesPath).flatMap { day -> [CleanupCandidate] in
            let dayPath = FileNode.joinedPath(archivesPath, day)
            return visibleNames(in: dayPath).compactMap { name in
                guard name.hasSuffix(".xcarchive") else { return nil }
                let path = FileNode.joinedPath(dayPath, name)
                guard let measurement = DiskMeasurement.measure(path: path),
                      measurement.byteCount >= Self.minimumByteCount
                else { return nil }
                return CleanupCandidate(
                    path: path,
                    category: .xcode,
                    title: String(name.dropLast(".xcarchive".count)),
                    detail: String(localized: "Archive · \(day)"),
                    byteCount: measurement.byteCount,
                    lastModified: measurement.lastModified,
                    isRecommended: false,
                    notes: [
                        .caution(
                            String(localized: "Not recreated"),
                            String(localized: "An archive holds the debug symbols of a build you may have shipped. They are needed to read its crash reports.")
                        )
                    ]
                )
            }
        }
    }

    // MARK: - Simulators

    private func simulatorCandidates() -> [CleanupCandidate] {
        guard let simctl = DeveloperTools.executable(named: "simctl"),
              let output = ProcessRunner.run(
                  simctl,
                  arguments: ["list", "devices", "unavailable", "--json"],
                  timeout: 20
              ),
              output.status == 0
        else { return [] }

        return Self.unavailableSimulators(fromJSON: output.standardOutput).compactMap { simulator in
            guard let measurement = DiskMeasurement.measure(path: simulator.devicePath),
                  measurement.byteCount >= Self.minimumByteCount
            else { return nil }
            return CleanupCandidate(
                id: "simulator:\(simulator.udid)",
                path: simulator.devicePath,
                category: .xcode,
                title: simulator.name,
                detail: String(localized: "Simulator · \(simulator.runtime) is no longer installed"),
                byteCount: measurement.byteCount,
                lastModified: measurement.lastModified,
                isRecommended: false,
                notes: [Self.permanentNote],
                removal: .deleteSimulator(udid: simulator.udid)
            )
        }
    }

    /// Reads the output of `simctl list devices unavailable --json`.
    static func unavailableSimulators(fromJSON data: Data) -> [Simulator] {
        struct Listing: Decodable {
            struct Device: Decodable {
                let udid: String
                let name: String
                let dataPath: String
                let isAvailable: Bool
            }

            let devices: [String: [Device]]
        }

        guard let listing = try? JSONDecoder().decode(Listing.self, from: data) else { return [] }
        return listing.devices
            .flatMap { runtime, devices in
                devices.filter { !$0.isAvailable }.map { device in
                    Simulator(
                        udid: device.udid,
                        name: device.name,
                        runtime: runtimeName(runtime),
                        // The data folder sits inside the device's own folder.
                        devicePath: FileNode.splitPath(device.dataPath).parentPath
                    )
                }
            }
            .sorted { ($0.runtime, $0.name, $0.udid) < ($1.runtime, $1.name, $1.udid) }
    }

    /// "com.apple.CoreSimulator.SimRuntime.iOS-17-4" becomes "iOS 17.4".
    static func runtimeName(_ identifier: String) -> String {
        let name = identifier.split(separator: ".").last.map(String.init) ?? identifier
        let parts = name.split(separator: "-")
        guard parts.count > 1 else { return name }
        return "\(parts[0]) \(parts.dropFirst().joined(separator: "."))"
    }

    static let permanentNote = CleanupNote.neutral(
        String(localized: "Deleted for good"),
        String(localized: "This does not go through the Bin, so it cannot be put back.")
    )

    private var xcodePath: String {
        FileNode.joinedPath(homePath, "Library/Developer/Xcode")
    }

    private func visibleNames(in path: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: path)) ?? [])
            .filter { !$0.hasPrefix(".") }
    }
}
