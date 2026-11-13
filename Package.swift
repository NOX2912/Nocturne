// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Nocturne",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "CSensors",
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreFoundation")]
        ),
        .executableTarget(name: "Nocturne", dependencies: ["CSensors"]),
    ]
)
