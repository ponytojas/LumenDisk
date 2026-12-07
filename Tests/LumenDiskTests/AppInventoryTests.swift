import Foundation
import Testing
@testable import LumenDisk

@MainActor
struct AppInventoryTests {
    @Test
    func listsAppsWithWhatTheirBundleSays() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try makeApp(in: folder, at: "Applications/Big.app", identifier: "com.example.big", bytes: 300_000)
        try makeApp(in: folder, at: "Applications/Utilities/Small.app", identifier: "com.example.small", bytes: 1_000)
        try folder.write("Applications/NotAnApp.txt")

        let apps = inventory(in: folder).apps()

        #expect(apps.map(\.name) == ["Big", "Small"])
        #expect(apps.first?.bundleIdentifier == "com.example.big")
        #expect(apps.first?.version == "2.1")
        #expect(apps.first.map { $0.byteCount >= 300_000 } == true)
    }

    @Test
    func findsLeftoversByExactIdentifierAndFlagsThoseFoundByName() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try makeApp(in: folder, at: "Applications/Sketchy.app", identifier: "com.example.sketchy", bytes: 1_000)
        for path in [
            "Library/Caches/com.example.sketchy/data",
            "Library/Preferences/com.example.sketchy.plist",
            "Library/Preferences/ByHost/com.example.sketchy.ABCD.plist",
            "Library/Saved Application State/com.example.sketchy.savedState/windows.plist",
            "Library/Group Containers/TEAM123.com.example.sketchy/shared",
            "Library/Application Support/Sketchy/library.db",
            // None of these belong to the app, however similar they look.
            "Library/Caches/com.example.sketchy2/data",
            "Library/Preferences/com.example.sketchyhelper.plist",
            "Library/Application Support/Sketchy Pro/library.db",
            "Library/Group Containers/TEAM123.com.example.other/shared"
        ] {
            try folder.write(path, bytes: 2_000)
        }
        let inventory = inventory(in: folder)
        let app = try #require(inventory.apps().first)

        let leftovers = inventory.leftovers(of: app)
        let names = Set(leftovers.map { "\($0.location)/\($0.name)" })

        #expect(names == [
            "Caches/com.example.sketchy",
            "Preferences/com.example.sketchy.plist",
            "Preferences/ByHost/com.example.sketchy.ABCD.plist",
            "Saved Application State/com.example.sketchy.savedState",
            "Group Containers/TEAM123.com.example.sketchy",
            "Application Support/Sketchy"
        ])
        #expect(leftovers.filter(\.isMatchedByName).map(\.name) == ["Sketchy"])
    }

    @Test
    func doesNotMatchOnIdentifiersOrNamesThatCouldReachElsewhere() {
        #expect(AppInventory.isUsableIdentifier("com.example.app"))
        #expect(!AppInventory.isUsableIdentifier("app"))
        #expect(!AppInventory.isUsableIdentifier("../../Documents"))
        #expect(!AppInventory.isUsableIdentifier("com.example/../x"))
        #expect(!AppInventory.isUsableIdentifier(".hidden.thing"))
        #expect(AppInventory.isUsableName("Sketch"))
        #expect(!AppInventory.isUsableName("X"))
        #expect(!AppInventory.isUsableName("a/b"))
    }

    @Test
    func preselectsOnlyTheLeftoversMatchedByIdentifier() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try makeApp(in: folder, at: "Applications/Sketchy.app", identifier: "com.example.sketchy", bytes: 1_000)
        try folder.write("Library/Caches/com.example.sketchy/data", bytes: 2_000)
        try folder.write("Library/Application Support/Sketchy/library.db", bytes: 2_000)
        let model = UninstallerModel(inventory: inventory(in: folder))

        await model.loadIfNeeded()
        let app = try #require(model.apps.first)
        await model.toggle(app)

        #expect(model.expandedAppID == app.id)
        #expect(model.leftovers.count == 2)
        #expect(model.selectedLeftovers == ["\(folder.path)/Library/Caches/com.example.sketchy"])
        #expect(model.selectedLeftoverByteCount >= 2_000)

        model.sortOrder = .name
        model.searchText = "zzz"
        #expect(model.visibleApps.isEmpty)

        await model.toggle(app)
        #expect(model.expandedAppID == nil)
        #expect(model.leftovers.isEmpty)
    }

    private func inventory(in folder: TemporaryFolder) -> AppInventory {
        AppInventory(
            applicationDirectories: ["\(folder.path)/Applications"],
            libraryPath: "\(folder.path)/Library"
        )
    }

    private func makeApp(
        in folder: TemporaryFolder,
        at relativePath: String,
        identifier: String,
        bytes: Int
    ) throws {
        let info: [String: Any] = [
            "CFBundleIdentifier": identifier,
            "CFBundleShortVersionString": "2.1"
        ]
        let contents = try folder.makeFolder("\(relativePath)/Contents")
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appending(path: "Info.plist"))
        try folder.write("\(relativePath)/Contents/MacOS/binary", bytes: bytes)
    }
}
