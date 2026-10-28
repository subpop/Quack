// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "QuackInterface",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "QuackInterface", targets: ["QuackInterface"])
    ],
    dependencies: [
        // Local path while InferenceKit is in development alongside Quack;
        // will become a versioned git reference once published.
        .package(path: "../../../InferenceKit")
    ],
    targets: [
        .target(
            name: "QuackInterface",
            dependencies: [
                .product(name: "InferenceKit", package: "InferenceKit")
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
