// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IncipitMacOS",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "IncipitApp",
            path: "Sources/IncipitApp"
        )
    ]
)
