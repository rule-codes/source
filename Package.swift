// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "source",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(
            name: "Source",
            targets: ["Source"]
        ),
        .library(
            name: "Source Standard Library Integration",
            targets: ["Source Standard Library Integration"]
        ),
        .library(
            name: "Source Apple Foundation Integration",
            targets: ["Source Apple Foundation Integration"]
        ),
    ],
    dependencies: [
        .package(
            url: "https://github.com/rule-codes/byte",
            branch: "main"
        ),
        .package(
            url: "https://github.com/rule-codes/text",
            branch: "main",
            traits: ["Byte"]
        ),
    ],
    targets: [
        .target(
            name: "Source",
            dependencies: [
                .product(name: "Byte", package: "byte"),
                .product(name: "Text", package: "text"),
            ]
        ),
        .target(
            name: "Source Standard Library Integration",
            dependencies: [.target(name: "Source"), .product(name: "Text", package: "text")]
        ),
        .target(
            name: "Source Apple Foundation Integration",
            dependencies: [
                .target(name: "Source"),
                .target(name: "Source Standard Library Integration"),
            ]
        ),
        .testTarget(
            name: "Source Tests",
            dependencies: [
                .target(name: "Source"), .target(name: "Source Standard Library Integration"), .product(name: "Text", package: "text"), .product(name: "Byte", package: "byte"),
            ],
            path: "Tests/Source Tests"
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
