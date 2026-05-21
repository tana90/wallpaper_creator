import Foundation

/// Parsed command-line options.
struct Options {
    var lightPath: String
    var darkPath: String
    var outputPath: String
    var quality: Double
    var deepColor: Bool
    var setAsWallpaper: Bool

    static let helpText = """
    wallpaper-creator — build a macOS Light/Dark dynamic wallpaper from two images.

    USAGE:
      wallpaper-creator --light <file> --dark <file> [options]

    REQUIRED:
      -l, --light <file>     Image shown in Light mode (frame 0)
      -d, --dark  <file>     Image shown in Dark mode  (frame 1)

    OPTIONS:
      -o, --output <file>    Output .heic path (default: wallpaper.heic)
      -q, --quality <0..1>   HEIC quality, 1.0 = maximum (default: 1.0)
          --no-deep-color    Encode 8-bit instead of 10-bit (smaller, more banding)
          --set              Set the result as the desktop wallpaper
      -h, --help             Show this help

    EXAMPLE:
      wallpaper-creator -l day.png -d night.png -o ~/Desktop/Mountains.heic --set

    Deep color (10-bit, Main10) is on by default — it is the maximum bit depth
    the HEIC/HEVC wallpaper format supports. Feed 16-bit PNG/TIFF sources for the
    cleanest gradients. Source images should share the same pixel dimensions.
    """

    /// Returns `nil` when help was requested (caller should print help and exit 0).
    static func parse(_ arguments: [String]) throws -> Options? {
        var light: String?
        var dark: String?
        var output = "wallpaper.heic"
        var quality = 1.0
        var deepColor = true
        var setAsWallpaper = false

        var iterator = arguments.makeIterator()
        var pending = iterator.next()

        // Splits "--key=value" into a value, otherwise consumes the next token.
        func takeValue(for flag: String, inlineValue: String?) throws -> String {
            if let inlineValue { return inlineValue }
            guard let next = iterator.next() else {
                throw WallpaperError.missingArgument("a value for \(flag)")
            }
            return next
        }

        while let raw = pending {
            defer { pending = iterator.next() }

            // Support both "--key value" and "--key=value".
            let key: String
            let inlineValue: String?
            if raw.hasPrefix("--"), let eq = raw.firstIndex(of: "=") {
                key = String(raw[..<eq])
                inlineValue = String(raw[raw.index(after: eq)...])
            } else {
                key = raw
                inlineValue = nil
            }

            switch key {
            case "-h", "--help":
                return nil
            case "-l", "--light":
                light = try takeValue(for: key, inlineValue: inlineValue)
            case "-d", "--dark":
                dark = try takeValue(for: key, inlineValue: inlineValue)
            case "-o", "--output":
                output = try takeValue(for: key, inlineValue: inlineValue)
            case "-q", "--quality":
                let value = try takeValue(for: key, inlineValue: inlineValue)
                guard let parsed = Double(value), (0.0...1.0).contains(parsed) else {
                    throw WallpaperError.invalidQuality(value)
                }
                quality = parsed
            case "--deep-color":
                deepColor = true
            case "--no-deep-color":
                deepColor = false
            case "--set":
                setAsWallpaper = true
            default:
                throw WallpaperError.unknownArgument(raw)
            }
        }

        guard let light else { throw WallpaperError.missingArgument("--light") }
        guard let dark else { throw WallpaperError.missingArgument("--dark") }

        return Options(
            lightPath: light,
            darkPath: dark,
            outputPath: output,
            quality: quality,
            deepColor: deepColor,
            setAsWallpaper: setAsWallpaper
        )
    }
}
