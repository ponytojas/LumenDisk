import Foundation

enum ScanFailure: LocalizedError {
    case cannotEnumerate(URL)

    var errorDescription: String? {
        switch self {
        case .cannotEnumerate(let url):
            String(localized: "Lumen couldn’t read \(url.path).")
        }
    }
}
