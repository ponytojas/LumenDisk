import Foundation
import Testing
@testable import LumenDisk

@MainActor
struct CleanupModelTests {
    @Test
    func refusesShallowPathsAsCleanupTargets() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        #expect(!CleanupRemover.isPlausibleTarget("/", homePath: home))
        #expect(!CleanupRemover.isPlausibleTarget(home, homePath: home))
        #expect(!CleanupRemover.isPlausibleTarget("\(home)/Documents", homePath: home))
        #expect(!CleanupRemover.isPlausibleTarget("relative/path/to/node_modules", homePath: home))
        #expect(!CleanupRemover.isPlausibleTarget("\(home)/dev/app/../../../node_modules", homePath: home))
        #expect(CleanupRemover.isPlausibleTarget("\(home)/dev/app/node_modules", homePath: home))
        #expect(CleanupRemover.isPlausibleTarget("\(home)/Library/Caches/Homebrew", homePath: home))
    }

    @Test
    func aCandidateContainsOnlyWhatIsInsideIt() {
        let worktree = candidate(path: "/Users/me/dev/app-feature")
        let inside = candidate(path: "/Users/me/dev/app-feature/node_modules")
        let lookalike = candidate(path: "/Users/me/dev/app-feature-2/node_modules")

        #expect(worktree.contains(inside))
        #expect(!worktree.contains(lookalike))
        #expect(!worktree.contains(worktree))
    }

    @Test
    func whatCannotBePutBackIsNeverSelectedByDefaultNorTreatedAsAFolder() {
        let branch = CleanupCandidate(
            id: "branch:/Users/me/dev/app:old",
            path: "/Users/me/dev/app",
            category: .branches,
            title: "old",
            detail: "",
            byteCount: 0,
            lastModified: 0,
            isRecommended: true,
            removal: .deleteBranch(repository: "/Users/me/dev/app", name: "old")
        )
        let artifact = candidate(path: "/Users/me/dev/app/node_modules")

        #expect(!branch.isRecommended)
        #expect(branch.id != branch.path)
        // A branch lives in the repository's folder without being that folder.
        #expect(!branch.contains(artifact))
        #expect(CleanupCategory.branches.requiresScan)
        #expect(!CleanupCategory.branches.isRegenerable)
        #expect(CleanupCategory.appCaches.isRegenerable)
    }

    @Test
    func deletingCachesDirectlyMakesOnlyThoseRemovalsPermanent() {
        let settings = AppSettings()
        let model = CleanupModel(settings: settings)
        let cache = CleanupCandidate(
            path: "/Users/me/Library/Caches/app",
            category: .appCaches,
            title: "app",
            detail: "",
            byteCount: 1,
            lastModified: 0,
            isRecommended: false
        )
        let artifact = candidate(path: "/Users/me/dev/app/node_modules")

        #expect(!model.isRemovedPermanently(cache))
        settings.deletesCachesDirectly = true
        #expect(model.isRemovedPermanently(cache))
        #expect(!model.isRemovedPermanently(artifact))
    }

    private func candidate(path: String) -> CleanupCandidate {
        CleanupCandidate(
            path: path,
            category: .projectArtifacts,
            title: path,
            detail: "",
            byteCount: 1,
            lastModified: 0,
            isRecommended: false
        )
    }
}
