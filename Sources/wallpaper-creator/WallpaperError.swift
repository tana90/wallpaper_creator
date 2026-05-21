import Foundation

/// Every failure path the tool can hit, with a human-readable message.
enum WallpaperError: Error, CustomStringConvertible {
    case missingArgument(String)
    case unknownArgument(String)
    case fileNotFound(URL)
    case cannotReadImage(URL)
    case cannotDecodeImage(URL)
    case metadataCreationFailed
    case cannotCreateDestination(URL)
    case finalizeFailed
    case invalidQuality(String)

    var description: String {
        switch self {
        case .missingArgument(let name):
            return "missing required argument \(name). Run with --help for usage."
        case .unknownArgument(let name):
            return "unknown argument '\(name)'. Run with --help for usage."
        case .fileNotFound(let url):
            return "file not found: \(url.path)"
        case .cannotReadImage(let url):
            return "could not open image source: \(url.path)"
        case .cannotDecodeImage(let url):
            return "could not decode image: \(url.path)"
        case .metadataCreationFailed:
            return "failed to build the apple_desktop appearance metadata."
        case .cannotCreateDestination(let url):
            return "could not create HEIC destination at \(url.path) (does the parent folder exist?)."
        case .finalizeFailed:
            return "failed to encode/write the HEIC file."
        case .invalidQuality(let value):
            return "invalid --quality '\(value)'. Use a number between 0.0 and 1.0."
        }
    }
}
