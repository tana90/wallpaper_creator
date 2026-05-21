import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers

/// Loads source images at full fidelity and encodes them into a single
/// macOS "appearance" dynamic wallpaper (light + dark) HEIC file.
enum WallpaperBuilder {

    private static let appleDesktopNamespace = "http://ns.apple.com/namespace/1.0/"
    private static let appleDesktopPrefix = "apple_desktop"

    /// A decoded source image plus the metadata we want to report to the user.
    struct LoadedImage {
        let cgImage: CGImage
        let url: URL

        var width: Int { cgImage.width }
        var height: Int { cgImage.height }

        /// An indexed (palette) image holds at most 256 distinct colors —
        /// a severe quality cap regardless of the encoder's bit depth.
        var isIndexed: Bool { cgImage.colorSpace?.model == .indexed }

        var summary: String {
            let colorSpace = (cgImage.colorSpace?.name as String?) ?? "untagged"
            var text = "\(width)×\(height) px · \(cgImage.bitsPerComponent)-bit/component · \(colorSpace)"
            if isIndexed {
                text += " · INDEXED palette, \(cgImage.bitsPerPixel)-bit (≤256 colors)"
            }
            return text
        }
    }

    /// What actually ended up in the written file, for confirmation.
    struct OutputInfo {
        let frameCount: Int
        let bitsPerComponent: Int
        let colorSpace: String
        let hasAppearanceMetadata: Bool
    }

    /// Decodes the original, full-resolution pixels — no thumbnailing, no
    /// downscaling. The source's color profile and bit depth are preserved so
    /// wide-gamut / high-bit-depth sources stay intact.
    static func loadImage(at url: URL) throws -> LoadedImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw WallpaperError.cannotReadImage(url)
        }
        let options: [CFString: Any] = [
            kCGImageSourceShouldCache: true,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cgImage = CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary) else {
            throw WallpaperError.cannotDecodeImage(url)
        }
        return LoadedImage(cgImage: cgImage, url: url)
    }

    /// Re-renders the image into a 16-bit/component RGB buffer so the HEVC
    /// encoder runs in deep-color (10-bit Main10) mode. For an 8-bit source
    /// this adds no new information but stops the encoder from re-quantizing to
    /// 8-bit, which is what causes visible banding in gradients. A source that
    /// is already ≥16-bit RGB is passed through untouched.
    private static func promoteToDeepColor(_ image: CGImage) -> CGImage {
        if image.bitsPerComponent >= 16, image.colorSpace?.model == .rgb {
            return image
        }
        // Keep a true RGB source's own profile. For indexed / grayscale / other
        // models, render into sRGB — the safe, widely-correct working space —
        // rather than re-tagging into a wider gamut the source never had.
        let colorSpace: CGColorSpace = {
            if let cs = image.colorSpace, cs.model == .rgb { return cs }
            return CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        }()
        let bitmapInfo = CGImageAlphaInfo.noneSkipLast.rawValue
            | CGBitmapInfo.byteOrder16Little.rawValue
        guard let context = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 16,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return image
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }

    /// Writes a 2-frame HEIC where frame 0 is the light image and frame 1 is
    /// the dark image, tagged with the `apple_desktop:apr` appearance plist so
    /// macOS swaps them with the system Light/Dark setting.
    ///
    /// - Parameters:
    ///   - quality: 0.0…1.0. 1.0 is the maximum quality ImageIO's HEIC encoder
    ///     offers (least compression).
    ///   - deepColor: when true, both frames are encoded as 10-bit HEIC.
    static func build(
        light: LoadedImage,
        dark: LoadedImage,
        output: URL,
        quality: Double,
        deepColor: Bool
    ) throws {
        // The appearance descriptor is a binary plist mapping appearance → frame
        // index: "l" = light frame, "d" = dark frame. macOS reads it from the
        // base64-encoded "apple_desktop:apr" XMP tag on the primary frame.
        let appearance: [String: Int] = ["l": 0, "d": 1]
        let plistData = try PropertyListSerialization.data(
            fromPropertyList: appearance,
            format: .binary,
            options: 0
        )
        let base64 = plistData.base64EncodedString()

        let metadata = CGImageMetadataCreateMutable()
        var registerError: Unmanaged<CFError>?
        guard CGImageMetadataRegisterNamespaceForPrefix(
            metadata,
            appleDesktopNamespace as CFString,
            appleDesktopPrefix as CFString,
            &registerError
        ) else {
            throw WallpaperError.metadataCreationFailed
        }
        guard let tag = CGImageMetadataTagCreate(
            appleDesktopNamespace as CFString,
            appleDesktopPrefix as CFString,
            "apr" as CFString,
            .string,
            base64 as CFString
        ) else {
            throw WallpaperError.metadataCreationFailed
        }
        guard CGImageMetadataSetTagWithPath(
            metadata,
            nil,
            "apple_desktop:apr" as CFString,
            tag
        ) else {
            throw WallpaperError.metadataCreationFailed
        }

        let lightImage = deepColor ? promoteToDeepColor(light.cgImage) : light.cgImage
        let darkImage = deepColor ? promoteToDeepColor(dark.cgImage) : dark.cgImage

        let heicType = UTType.heic.identifier as CFString
        guard let destination = CGImageDestinationCreateWithURL(
            output as CFURL,
            heicType,
            2,
            nil
        ) else {
            throw WallpaperError.cannotCreateDestination(output)
        }

        let frameOptions: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality
        ]

        // Frame 0 (light) carries the appearance metadata for the whole file.
        CGImageDestinationAddImageAndMetadata(
            destination,
            lightImage,
            metadata,
            frameOptions as CFDictionary
        )
        // Frame 1 (dark).
        CGImageDestinationAddImage(
            destination,
            darkImage,
            frameOptions as CFDictionary
        )

        guard CGImageDestinationFinalize(destination) else {
            throw WallpaperError.finalizeFailed
        }
    }

    /// Reads the file back so we can report exactly what was written.
    static func inspect(_ url: URL) -> OutputInfo? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil)
        var hasAppearance = false
        if let metadata {
            hasAppearance = CGImageMetadataCopyTagWithPath(
                metadata, nil, "apple_desktop:apr" as CFString
            ) != nil
        }
        return OutputInfo(
            frameCount: count,
            bitsPerComponent: image?.bitsPerComponent ?? 0,
            colorSpace: (image?.colorSpace?.name as String?) ?? "unknown",
            hasAppearanceMetadata: hasAppearance
        )
    }
}
