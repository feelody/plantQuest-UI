// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "PlantQuestBadges",
    platforms: [
        .iOS(.v18),
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "PlantQuestBadges",
            targets: ["PlantQuestBadges"]
        ),
    ],
    dependencies: [
        .package(path: "../PlantQuestContracts"),
    ],
    targets: [
        .target(
            name: "PlantQuestBadges",
            dependencies: [
                .product(
                    name: "PlantQuestContracts",
                    package: "PlantQuestContracts"
                ),
            ]
        ),
        .testTarget(
            name: "PlantQuestBadgesTests",
            dependencies: [
                "PlantQuestBadges",
                .product(
                    name: "PlantQuestContracts",
                    package: "PlantQuestContracts"
                ),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
