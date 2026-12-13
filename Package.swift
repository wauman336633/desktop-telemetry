// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DesktopTelemetry",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "TelemetryCore", targets: ["TelemetryCore"]),
        .executable(name: "DesktopTelemetry", targets: ["DesktopTelemetryApp"])
    ],
    targets: [
        .target(
            name: "TelemetryCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("Foundation")
            ]
        ),
        .executableTarget(
            name: "DesktopTelemetryApp",
            dependencies: ["TelemetryCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "TelemetryCoreTests",
            dependencies: ["TelemetryCore"]
        )
    ]
)
