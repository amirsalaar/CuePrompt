// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "CuePrompt",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "0.15.0"),
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        .executableTarget(
            name: "CuePrompt",
            dependencies: [
                "WhisperKit",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            path: "Sources",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "CuePromptTests",
            dependencies: ["CuePrompt"],
            path: "Tests",
            exclude: ["Fixtures"]
        )
    ]
)
