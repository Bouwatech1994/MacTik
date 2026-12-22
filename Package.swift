// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacAppDashboard",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AppMetrics", targets: ["AppMetrics"]),
        .executable(name: "MacAppDashboard", targets: ["MacAppDashboard"]),
        .executable(name: "AppMetricsDump", targets: ["AppMetricsDump"]),
    ],
    targets: [
        .target(
            name: "AppMetrics",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
            ]
        ),
        .executableTarget(
            name: "MacAppDashboard",
            dependencies: ["AppMetrics"],
            resources: [.process("Resources")]
        ),
        .executableTarget(
            name: "AppMetricsDump",
            dependencies: ["AppMetrics"]
        ),
        .testTarget(
            name: "AppMetricsTests",
            dependencies: ["AppMetrics"]
        ),
    ]
)
