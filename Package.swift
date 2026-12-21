// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "LyricsKu",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LyricsKu", targets: ["LyricsKu"]),
        .library(name: "LyricsCore", targets: ["LyricsCore"]),
    ],
    targets: [
        .target(
            name: "LyricsCore",
            path: "Sources/LyricsCore"
        ),
        .executableTarget(
            name: "LyricsKu",
            dependencies: ["LyricsCore"],
            path: "Sources/LyricsKu",
            resources: [.copy("Chrome/snippet.js")]
        ),
        .testTarget(
            name: "LyricsCoreTests",
            dependencies: ["LyricsCore"],
            path: "Tests/LyricsCoreTests"
        ),
    ]
)
