// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FancyZonesMac",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "FancyZonesCore"),
        .executableTarget(name: "FancyZonesMac", dependencies: ["FancyZonesCore"]),
        .testTarget(name: "FancyZonesCoreTests", dependencies: ["FancyZonesCore"]),
    ]
)
