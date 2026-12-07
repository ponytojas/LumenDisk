import Foundation

@main
struct ScannerBenchmark {
    static func main() async throws {
        guard let path = CommandLine.arguments.dropFirst().first else {
            print("Usage: scanner-benchmark <folder>")
            return
        }

        let url = URL(filePath: path, directoryHint: .isDirectory)
        let clock = ContinuousClock()
        let start = clock.now
        let result = try await DiskScanner().scan(url: url) { _ in }
        let elapsed = start.duration(to: clock.now)
        let components = elapsed.components
        let seconds = Double(components.seconds)
            + Double(components.attoseconds) / 1_000_000_000_000_000_000

        print("Path: \(url.path)")
        print("Time: \(seconds.formatted(.number.precision(.fractionLength(3)))) seconds")
        print("Files: \(result.indexedFileCount.formatted())")
        print("Directories: \(result.indexedDirectoryCount.formatted())")
        print("Collapsed dependencies: \(result.collapsedDependencyCount.formatted())")
        print("Allocated: \(result.byteCount.formatted(.byteCount(style: .file)))")
        print("Direct children: \(result.children.count.formatted())")

        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        print("Peak memory: \(Int64(usage.ru_maxrss).formatted(.byteCount(style: .memory)))")
    }
}
