import Foundation

/// Finds command-line tools inside the selected developer tools. The shims in
/// `/usr/bin` are deliberately not used: on a Mac without developer tools they open an
/// install prompt.
enum DeveloperTools {
    static func executable(named name: String) -> URL? {
        guard let developerPath else { return nil }
        let tool = URL(filePath: developerPath).appending(path: "usr/bin/\(name)")
        return FileManager.default.isExecutableFile(atPath: tool.path) ? tool : nil
    }

    private static let developerPath: String? = {
        let selector = URL(filePath: "/usr/bin/xcode-select")
        guard let output = ProcessRunner.run(selector, arguments: ["-p"], timeout: 5),
              output.status == 0,
              let path = String(data: output.standardOutput, encoding: .utf8)?
                  .trimmingCharacters(in: .whitespacesAndNewlines),
              !path.isEmpty
        else { return nil }
        return path
    }()
}
