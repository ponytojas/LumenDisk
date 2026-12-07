import Foundation
import Testing
@testable import LumenDisk

struct StartupDiskScanPolicyTests {
    @Test
    func omitsMountedAndImplementationVolumesOnlyForStartupScan() {
        let startupRoot = URL(filePath: "/", directoryHint: .isDirectory)
        let folderRoot = URL(filePath: "/tmp/example", directoryHint: .isDirectory)
        let volumes = URL(filePath: "/Volumes", directoryHint: .isDirectory)
        let implementationVolumes = URL(filePath: "/System/Volumes", directoryHint: .isDirectory)
        let applications = URL(filePath: "/Applications", directoryHint: .isDirectory)

        #expect(StartupDiskScanPolicy.shouldOmit(volumes, scanRoot: startupRoot))
        #expect(StartupDiskScanPolicy.shouldOmit(implementationVolumes, scanRoot: startupRoot))
        #expect(!StartupDiskScanPolicy.shouldOmit(applications, scanRoot: startupRoot))
        #expect(!StartupDiskScanPolicy.shouldOmit(volumes, scanRoot: folderRoot))
    }
}
