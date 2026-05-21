import Foundation

func setDesktopWallpaper(_ url: URL) throws {
    let script = "tell application \"System Events\" to tell every desktop to set picture to \"\(url.path)\""
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = ["-e", script]
    try process.run()
    process.waitUntilExit()
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("Error: \(message)\n".utf8))
    exit(1)
}

let arguments = Array(CommandLine.arguments.dropFirst())

do {
    guard let options = try Options.parse(arguments) else {
        print(Options.helpText)
        exit(0)
    }

    let lightURL = URL(fileURLWithPath: options.lightPath)
    let darkURL = URL(fileURLWithPath: options.darkPath)
    let outputURL = URL(fileURLWithPath: options.outputPath)

    let fileManager = FileManager.default
    guard fileManager.fileExists(atPath: lightURL.path) else {
        throw WallpaperError.fileNotFound(lightURL)
    }
    guard fileManager.fileExists(atPath: darkURL.path) else {
        throw WallpaperError.fileNotFound(darkURL)
    }

    print("Light · \(lightURL.lastPathComponent)")
    let light = try WallpaperBuilder.loadImage(at: lightURL)
    print("        \(light.summary)")

    print("Dark  · \(darkURL.lastPathComponent)")
    let dark = try WallpaperBuilder.loadImage(at: darkURL)
    print("        \(dark.summary)")

    for image in [light, dark] where image.isIndexed {
        FileHandle.standardError.write(Data(
            "Warning: \(image.url.lastPathComponent) is an indexed (palette) PNG — capped at 256 colors, which causes banding no matter the encoder. Re-export it as full RGB (24-bit) or 16-bit for true quality.\n".utf8
        ))
    }

    if light.width != dark.width || light.height != dark.height {
        FileHandle.standardError.write(Data(
            "Warning: images have different dimensions (\(light.width)×\(light.height) vs \(dark.width)×\(dark.height)). macOS will scale them; use identical sizes for best results.\n".utf8
        ))
    }

    let depthText = options.deepColor ? "10-bit deep color" : "8-bit"
    print("Encoding HEIC · quality \(options.quality) · \(depthText)…")
    try WallpaperBuilder.build(
        light: light,
        dark: dark,
        output: outputURL,
        quality: options.quality,
        deepColor: options.deepColor
    )

    let attributes = try? fileManager.attributesOfItem(atPath: outputURL.path)
    let byteCount = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    let sizeText = ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
    print("Done · \(outputURL.path) (\(sizeText))")

    if let info = WallpaperBuilder.inspect(outputURL) {
        let metaText = info.hasAppearanceMetadata ? "present" : "MISSING"
        print("Verified · \(info.frameCount) frames · \(info.bitsPerComponent)-bit/component · \(info.colorSpace) · appearance metadata \(metaText)")
        if !info.hasAppearanceMetadata {
            FileHandle.standardError.write(Data("Warning: appearance metadata is missing — macOS will treat this as a static image.\n".utf8))
        }
    }

    if options.setAsWallpaper {
        try setDesktopWallpaper(outputURL)
        print("Set as desktop wallpaper.")
    } else {
        print("Set it via System Settings → Wallpaper, or re-run with --set.")
    }
} catch let error as WallpaperError {
    fail(error.description)
} catch {
    fail("\(error)")
}
