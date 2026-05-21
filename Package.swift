// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "wallpaper-creator",
    platforms: [.macOS(.v12)],
    targets: [
        .executableTarget(
            name: "wallpaper-creator",
            path: "Sources/wallpaper-creator"
        )
    ]
)
