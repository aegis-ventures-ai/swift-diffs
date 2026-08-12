// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SwiftDiffs",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "SwiftDiffs",
            targets: ["SwiftDiffs"]
        ),
    ],
    targets: [
        .target(
            name: "SwiftDiffs",
            path: "Sources/SwiftDiffs",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
        .testTarget(
            name: "SwiftDiffsTests",
            dependencies: ["SwiftDiffs"],
            path: "Tests/SwiftDiffsTests",
            resources: [
                .copy("Fixtures"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
