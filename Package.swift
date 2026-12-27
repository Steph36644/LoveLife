// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LoveLife",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LoveLifeCore", targets: ["LoveLifeCore"]),
        .executable(name: "LoveLifeDesktop", targets: ["LoveLifeDesktop"]),
        .executable(name: "lovelife", targets: ["LoveLifeCLI"]),
    ],
    targets: [
        .target(name: "LoveLifeCore", exclude: ["AGENTS.md"]),
        .executableTarget(
            name: "LoveLifeDesktop", dependencies: ["LoveLifeCore"], exclude: ["AGENTS.md"]
        ),
        .executableTarget(
            name: "LoveLifeCLI", dependencies: ["LoveLifeCore"], exclude: ["AGENTS.md"]
        ),
        .testTarget(name: "LoveLifeCoreTests", dependencies: ["LoveLifeCore"]),
    ]
)
