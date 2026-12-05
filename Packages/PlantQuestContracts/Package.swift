// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "PlantQuestContracts",
    platforms: [
        .iOS(.v18),
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "PlantQuestContracts",
            targets: ["PlantQuestContracts"]
        ),
    ],
    targets: [
        .target(name: "PlantQuestContracts"),
        .testTarget(
            name: "PlantQuestContractsTests",
            dependencies: ["PlantQuestContracts"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
