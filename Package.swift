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
            name: "Source Identity",
            targets: ["Source Identity"]
        ),
        .library(
            name: "Source Swift",
            targets: ["Source Swift"]
        ),
        .library(
            name: "Source Swift Conformance",
            targets: ["Source Swift Conformance"]
        ),
        .library(
            name: "Source Swift Rename",
            targets: ["Source Swift Rename"]
        ),
        .library(
            name: "Source Swift Safety",
            targets: ["Source Swift Safety"]
        ),
    ],
    traits: [
        .trait(
            name: "SwiftSyntax",
            description: "Reading and rewriting Swift source by its syntax: every product whose name says Swift, and Source Identity. Takes swift-syntax."
        )
    ],
    dependencies: [
        .package(
            url: "https://github.com/rule-codes/byte",
            branch: "main"
        ),
        .package(
            url: "https://github.com/rule-codes/path",
            branch: "main"
        ),
        .package(
            url: "https://github.com/rule-codes/text",
            branch: "main",
            traits: ["Byte"]
        ),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/ecma-48", branch: "main"),
        .package(url: "https://github.com/rule-codes/nist-fips-180", branch: "main"),
        .package(url: "https://github.com/rule-codes/product", branch: "main", traits: ["Macro"]),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
        .package(url: "https://github.com/rule-codes/tagged", branch: "main"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "604.0.0"..<"605.0.0"),
    ],
    targets: [
        .target(
            name: "Source",
            dependencies: [
                .product(name: "Byte", package: "byte"),
                .product(name: "Path", package: "path"),
                .product(name: "Text", package: "text"),
            ]
        ),
        .target(
            name: "Source Standard Library Integration",
            dependencies: [.target(name: "Source"), .product(name: "Path", package: "path"), .product(name: "Text", package: "text")]
        ),
        .testTarget(
            name: "Source Tests",
            dependencies: [
                .target(name: "Source"), .target(name: "Source Standard Library Integration"), .product(name: "Text", package: "text"), .product(name: "Byte", package: "byte"),
            ],
            path: "Tests/Source Tests"
        ),
        .target(
            name: "Source Identity",
            dependencies: [
                .target(name: "Source"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["SwiftSyntax"])),
            ]
        ),
        .testTarget(
            name: "Source Identity Tests",
            dependencies: [
                .target(name: "Source"),
                .target(name: "Source Identity"),
            ]
        ),
        .target(
            name: "Source Swift",
            dependencies: [
                .target(name: "Source"),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["SwiftSyntax"])),
            ]
        ),
        .testTarget(
            name: "Source Swift Tests",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["SwiftSyntax"])),
                .target(name: "Source"),
                .target(name: "Source Swift"),
            ]
        ),
        .target(
            name: "Source Swift Conformance",
            dependencies: [
                .target(name: "Source"),
                .target(name: "Source Identity"),
                .target(name: "Source Swift"),
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["SwiftSyntax"])),
            ]
        ),
        .testTarget(
            name: "Source Swift Conformance Tests",
            dependencies: [
                .target(name: "Source"),
                .target(name: "Source Identity"),
                .target(name: "Source Swift"),
                .target(name: "Source Swift Conformance"),
                .product(name: "Path", package: "path", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions", condition: .when(traits: ["SwiftSyntax"])),
            ]
        ),
        .target(
            name: "Source Swift Rename",
            dependencies: [
                .target(name: "Source"),
                .target(name: "Source Swift"),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Text", package: "text", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["SwiftSyntax"])),
            ]
        ),
        .testTarget(
            name: "Source Swift Rename Tests",
            dependencies: [
                .target(name: "Source"),
                .target(name: "Source Swift"),
                .target(name: "Source Swift Rename"),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Text", package: "text", condition: .when(traits: ["SwiftSyntax"])),
            ]
        ),
        .target(
            name: "Source Swift Safety",
            dependencies: [
                .target(name: "Source"),
                .target(name: "Source Identity"),
                .target(name: "Source Swift"),
                .product(name: "Path", package: "path", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["SwiftSyntax"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["SwiftSyntax"])),
            ]
        ),
        .testTarget(
            name: "Source Swift Safety Tests",
            dependencies: [
                .target(name: "Source"),
                .target(name: "Source Identity"),
                .target(name: "Source Swift"),
                .target(name: "Source Swift Safety"),
                .product(name: "Path", package: "path", condition: .when(traits: ["SwiftSyntax"])),
            ]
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
