// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IncipitMacOS",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "IncipitApp", targets: ["IncipitApp"])
    ],
    targets: [
        // The generated C module: UniFFI's modulemap plus the Rust header.
        .target(
            name: "incipit_ffiFFI",
            path: "Sources/incipit_ffiFFI",
            publicHeadersPath: "."
        ),
        // The generated Swift wrapper around the C module.
        .target(
            name: "IncipitFFI",
            dependencies: ["incipit_ffiFFI"],
            path: "Sources/IncipitFFI"
        ),
        .executableTarget(
            name: "IncipitApp",
            dependencies: ["IncipitFFI"],
            path: "Sources/IncipitApp",
            linkerSettings: [
                .unsafeFlags(["-L", "Vendor"]),
                .linkedLibrary("incipit_ffi"),
                .linkedFramework("Security"),
                .linkedFramework("CoreFoundation")
            ]
        )
    ]
)
