import Foundation
import Testing
@testable import LumenDisk

@MainActor
struct AppSettingsTests {
    @Test
    func excludesAFolderAndEverythingInsideIt() {
        let settings = AppSettings()

        settings.exclude("/Users/me/dev/keep/")
        settings.exclude("/Users/me/dev/keep")
        settings.exclude("/")
        settings.exclude("relative")

        #expect(settings.excludedPaths == ["/Users/me/dev/keep"])
        #expect(settings.isExcluded("/Users/me/dev/keep"))
        #expect(settings.isExcluded("/Users/me/dev/keep/node_modules"))
        #expect(!settings.isExcluded("/Users/me/dev/keeper/node_modules"))

        settings.removeExclusion("/Users/me/dev/keep")
        #expect(!settings.isExcluded("/Users/me/dev/keep"))
    }

    @Test
    func remembersWhatWasSet() throws {
        let suiteName = "lumen-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        #expect(!settings.deletesCachesDirectly)
        #expect(!settings.showsMenuBarItem)
        #expect(settings.lowSpaceThresholdGigabytes == 0)
        settings.exclude("/Users/me/dev/keep")
        settings.deletesCachesDirectly = true
        settings.showsMenuBarItem = true
        settings.lowSpaceThresholdGigabytes = 20
        settings.lastShownPath = "/Users/me"

        let reopened = AppSettings(defaults: defaults)
        #expect(reopened.excludedPaths == ["/Users/me/dev/keep"])
        #expect(reopened.deletesCachesDirectly)
        #expect(reopened.showsMenuBarItem)
        #expect(reopened.lowSpaceThresholdGigabytes == 20)
        #expect(reopened.lastShownPath == "/Users/me")
    }

    @Test
    func warnsOnceEachTimeFreeSpaceFallsBelowTheThreshold() {
        var hasWarned = false
        func check(_ gigabytes: Int64, threshold: Int = 10) -> Bool {
            FreeSpaceMonitor.shouldWarn(
                availableByteCount: gigabytes * 1_000_000_000,
                thresholdGigabytes: threshold,
                hasWarned: &hasWarned
            )
        }

        #expect(!check(50))
        #expect(check(8))
        #expect(!check(7))
        #expect(!check(30))
        #expect(check(9))
        // Turned off: never warns, and forgets that it had.
        #expect(!check(1, threshold: 0))
        #expect(check(1))
    }
}
