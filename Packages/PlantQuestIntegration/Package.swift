// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "PlantQuestIntegration",
    platforms: [
        .iOS(.v18),
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "PlantQuestIntegration",
            targets: ["PlantQuestIntegration"]
        ),
    ],
    dependencies: [
        .package(path: "../PlantQuestContracts"),
        .package(path: "../PlantQuestBadges"),
    ],
    targets: [
        .target(
            name: "PlantQuestIntegration",
            dependencies: [
                .product(name: "PlantQuestContracts", package: "PlantQuestContracts"),
                .product(name: "PlantQuestBadges", package: "PlantQuestBadges"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
