import Foundation

/// A broad kind of file, told from its name.
enum FileCategory: String, CaseIterable, Identifiable, Sendable {
    case video
    case images
    case audio
    case documents
    case archives
    case diskImages
    case code
    case apps
    /// Dependency and build folders, which are measured as a whole.
    case dependencies
    case other

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .video:
            String(localized: "Video")
        case .images:
            String(localized: "Images")
        case .audio:
            String(localized: "Audio")
        case .documents:
            String(localized: "Documents")
        case .archives:
            String(localized: "Archives")
        case .diskImages:
            String(localized: "Disk images")
        case .code:
            String(localized: "Code")
        case .apps:
            String(localized: "Apps")
        case .dependencies:
            String(localized: "Dependencies")
        case .other:
            String(localized: "Other")
        }
    }

    var systemImage: String {
        switch self {
        case .video:
            "film"
        case .images:
            "photo"
        case .audio:
            "waveform"
        case .documents:
            "doc.richtext"
        case .archives:
            "archivebox"
        case .diskImages:
            "opticaldiscdrive"
        case .code:
            "chevron.left.forwardslash.chevron.right"
        case .apps:
            "app"
        case .dependencies:
            "shippingbox"
        case .other:
            "doc"
        }
    }

    /// The categories a single file can have.
    static let fileCategories: [FileCategory] = [
        .video, .images, .audio, .documents, .archives, .diskImages, .code, .other
    ]

    static func category(forFileNamed name: String) -> FileCategory {
        let utf8 = name.utf8
        guard let dot = utf8.lastIndex(of: UInt8(ascii: ".")), dot != utf8.startIndex else {
            return .other
        }
        return byExtension[name[utf8.index(after: dot)...].lowercased()] ?? .other
    }

    private static let byExtension: [String: FileCategory] = {
        let extensions: [FileCategory: [String]] = [
            .video: ["mov", "mp4", "m4v", "avi", "mkv", "webm", "wmv", "flv", "mpg", "mpeg", "mts"],
            .images: [
                "jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "tiff", "tif", "bmp", "raw",
                "cr2", "cr3", "nef", "arw", "dng", "psd", "svg", "ico", "icns"
            ],
            .audio: ["mp3", "m4a", "wav", "flac", "aac", "aiff", "aif", "ogg", "opus", "wma", "caf"],
            .documents: [
                "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key",
                "txt", "md", "rtf", "epub", "csv", "odt", "ods"
            ],
            .archives: ["zip", "tar", "gz", "tgz", "bz2", "xz", "zst", "7z", "rar", "jar", "war"],
            .diskImages: ["dmg", "iso", "img", "pkg", "sparseimage", "sparsebundle", "vmdk", "qcow2", "vdi"],
            .code: [
                "swift", "m", "h", "c", "cc", "cpp", "hpp", "rs", "go", "py", "rb", "js", "jsx",
                "ts", "tsx", "java", "kt", "cs", "php", "html", "css", "scss", "json", "yaml",
                "yml", "toml", "xml", "sh", "sql", "lock"
            ]
        ]
        var lookup: [String: FileCategory] = [:]
        for (category, names) in extensions {
            for name in names {
                lookup[name] = category
            }
        }
        return lookup
    }()
}
