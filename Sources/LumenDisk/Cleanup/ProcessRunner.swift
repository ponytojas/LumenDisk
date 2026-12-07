import Foundation

/// Runs a command without a shell and returns what it printed.
enum ProcessRunner {
    struct Output: Sendable {
        let status: Int32
        let standardOutput: Data
    }

    static func run(
        _ executable: URL,
        arguments: [String],
        environment: [String: String] = [:],
        input: Data? = nil,
        timeout: TimeInterval = 15
    ) -> Output? {
        let process = Process()
        let pipe = Pipe()
        let inputPipe = input.map { _ in Pipe() }
        process.executableURL = executable
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        process.standardInput = inputPipe ?? FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }

        let watchdog = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        if let input, let inputPipe {
            // Callers keep input small enough to fit the pipe's buffer in one write.
            try? inputPipe.fileHandleForWriting.write(contentsOf: input)
            try? inputPipe.fileHandleForWriting.close()
        }
        // Drain the pipe before waiting, or a chatty process blocks on a full buffer.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()

        guard process.terminationReason == .exit else { return nil }
        return Output(status: process.terminationStatus, standardOutput: data)
    }
}
