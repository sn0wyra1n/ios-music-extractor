// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "iOSMusicExtractor",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "iOSMusicExtractor", targets: ["iOSMusicExtractor"]),
        .executable(name: "iOSMusicScanner", targets: ["iOSMusicScanner"])
    ],
    targets: [
        .executableTarget(
            name: "iOSMusicExtractor",
            path: "Sources/iOSMusicExtractor",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "iOSMusicScanner",
            path: "Sources/iOSMusicScanner",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        )
    ]
)
