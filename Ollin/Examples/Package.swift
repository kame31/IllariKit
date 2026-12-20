// swift-tools-version: 6.3
import PackageDescription

let sketches = ["ColorPicker", "SceneLauncher", "GradientDesigner", "RealtimePlayground"]
let common: [Target.Dependency] = [
    .product(name: "IllariKit", package: "IllariKit"),
    .product(name: "Ollin", package: "Ollin"),
]
let package = Package(
    name: "IllariExamples",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(name: "IllariKit", path: "../.."),
        .package(
            url: "https://github.com/eaviles/Ollin.git", revision: "8e43b5381a68de8ce0e7513e19e83874f9e0015c"),
    ],
    targets: [
        .executableTarget(name: "FirstLight", dependencies: common, path: "00-FirstLight"),
        .target(name: "Studio", dependencies: common, path: "Shared"),
    ]
        + sketches.enumerated().map { index, name in
            .executableTarget(
                name: name,
                dependencies: common + ["Studio"]
                    + (index == 0 ? [.product(name: "OllinOSC", package: "Ollin")] : []),
                path: "0\(index + 1)-\(name)")
        }
)
