// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ArmouryCrate",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ArmouryCrate", targets: ["ArmouryCrate"]),
    ],
    targets: [
        .target(
            name: "CSMC",
            path: "Sources/CSMC",
            publicHeadersPath: "include"
        ),
        .executableTarget(
            name: "ArmouryCrate",
            dependencies: ["CSMC"],
            path: "Sources/ArmouryCrate",
            swiftSettings: [
                .unsafeFlags(["-strict-concurrency=minimal"]),
            ],
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit"),
            ]
        ),
    ]
)
