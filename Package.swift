// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "IllariKit",
    platforms: [.macOS("26.0")],
    products: [.library(name: "IllariKit", targets: ["IllariKit"])],
    dependencies: [
        .package(
            url: "https://github.com/eaviles/Ollin.git", revision: "8e43b5381a68de8ce0e7513e19e83874f9e0015c")
    ],
    targets: [
        .target(
            name: "IllariKit",
            dependencies: [
                .product(name: "Ollin", package: "Ollin"),
                .product(name: "OllinOSC", package: "Ollin"),
            ], path: "Ollin/Sources/IllariKit"),
        .testTarget(
            name: "IllariKitTests",
            dependencies: [
                "IllariKit", .product(name: "OllinOSC", package: "Ollin"),
            ], path: "Ollin/Tests/IllariKitTests"),
    ]
)
