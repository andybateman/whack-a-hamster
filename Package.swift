// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "whack-a-hamster",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "OpenKeypad"),
        .target(name: "Hamsters", dependencies: ["OpenKeypad"]),
        .executableTarget(name: "WhackAHamster", dependencies: ["Hamsters", "OpenKeypad"]),
        .testTarget(name: "OpenKeypadTests", dependencies: ["OpenKeypad"]),
        .testTarget(name: "HamstersTests", dependencies: ["Hamsters"])
    ]
)
