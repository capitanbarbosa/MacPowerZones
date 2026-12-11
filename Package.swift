// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacPowerZones",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "MacPowerZonesCore"),
        .executableTarget(name: "MacPowerZones", dependencies: ["MacPowerZonesCore"]),
        .testTarget(name: "MacPowerZonesCoreTests", dependencies: ["MacPowerZonesCore"]),
    ]
)
