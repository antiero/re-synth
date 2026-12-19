// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ReSynth",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ReSynth", targets: ["ReSynth"])
    ],
    targets: [
        .executableTarget(
            name: "ReSynth",
            path: "Sources/ReSynth"
        )
    ]
)
