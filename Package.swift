// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Qubit3D",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Qubit3D", targets: ["Qubit3D"]),
        .executable(name: "QubitBench", targets: ["QubitBench"]),
        .library(name: "QubitCore", targets: ["QubitCore"]),
    ],
    targets: [
        .target(name: "QubitCore"),
        .executableTarget(name: "Qubit3D", dependencies: ["QubitCore"]),
        .executableTarget(name: "QubitBench", dependencies: ["QubitCore"]),
        .testTarget(name: "QubitCoreTests", dependencies: ["QubitCore"]),
    ]
)
