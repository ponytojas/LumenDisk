import Foundation
import Testing
@testable import LumenDisk

struct XcodeCleanupSourceTests {
    @Test
    func picksTheNewestSystemAmongDeviceSupportFolders() {
        let names = ["17.4 (21E219)", "iPhone15,2 18.1 (22B83)", "16.7.2 (20H115)", "18.0 (22A3354)"]

        #expect(XcodeCleanupSource.newestDeviceSupport(among: names) == "iPhone15,2 18.1 (22B83)")
        #expect(XcodeCleanupSource.version(in: "17.10 (21E219)") == [17, 10])
        // 17.10 is newer than 17.4, which comparing as text would get wrong.
        #expect(XcodeCleanupSource.newestDeviceSupport(among: ["17.4 (a)", "17.10 (b)"]) == "17.10 (b)")
        #expect(XcodeCleanupSource.newestDeviceSupport(among: []) == nil)
    }

    @Test
    func readsTheSimulatorsWhoseRuntimeIsGone() {
        let json = """
        {"devices": {
          "com.apple.CoreSimulator.SimRuntime.iOS-17-4": [
            {"udid": "AAAA", "name": "iPhone 15", "isAvailable": false,
             "dataPath": "/Users/me/Library/Developer/CoreSimulator/Devices/AAAA/data"},
            {"udid": "BBBB", "name": "iPhone 15 Pro", "isAvailable": true,
             "dataPath": "/Users/me/Library/Developer/CoreSimulator/Devices/BBBB/data"}
          ],
          "com.apple.CoreSimulator.SimRuntime.watchOS-10-0": []
        }}
        """

        let simulators = XcodeCleanupSource.unavailableSimulators(fromJSON: Data(json.utf8))

        #expect(simulators == [
            XcodeCleanupSource.Simulator(
                udid: "AAAA",
                name: "iPhone 15",
                runtime: "iOS 17.4",
                devicePath: "/Users/me/Library/Developer/CoreSimulator/Devices/AAAA"
            )
        ])
        #expect(XcodeCleanupSource.unavailableSimulators(fromJSON: Data("nonsense".utf8)).isEmpty)
    }

    @Test
    func suggestsOldDeviceSupportAndListsArchivesWithoutSelectingThem() throws {
        let home = try TemporaryFolder()
        defer { home.remove() }
        let megabyte = 1_048_576
        try home.write("Library/Developer/Xcode/iOS DeviceSupport/17.4 (21E219)/Symbols/a", bytes: 2 * megabyte)
        try home.write("Library/Developer/Xcode/iOS DeviceSupport/18.1 (22B83)/Symbols/a", bytes: 2 * megabyte)
        try home.write("Library/Developer/Xcode/iOS DeviceSupport/tiny/a", bytes: 10)
        try home.write("Library/Developer/Xcode/Archives/2026-01-02/App 1.0.xcarchive/dSYMs/a", bytes: 2 * megabyte)

        let source = XcodeCleanupSource(homePath: home.path)
        let candidates = source.deviceSupportCandidates() + source.archiveCandidates()
        let byTitle = Dictionary(uniqueKeysWithValues: candidates.map { ($0.title, $0) })

        #expect(Set(byTitle.keys) == ["17.4 (21E219)", "18.1 (22B83)", "App 1.0"])
        #expect(byTitle["17.4 (21E219)"]?.isRecommended == true)
        #expect(byTitle["18.1 (22B83)"]?.isRecommended == false)
        #expect(byTitle["App 1.0"]?.isRecommended == false)
        #expect(byTitle["App 1.0"]?.notes.first?.tone == .caution)
        #expect(candidates.allSatisfy { $0.category == .xcode })
    }
}
