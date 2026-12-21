// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "sandboxOS",
    products: [.library(name: "SandboxCore", targets: ["SandboxCore"])],
    targets: [
        .target(name: "SandboxCore"),
        .testTarget(name: "SandboxCoreTests", dependencies: ["SandboxCore"])
    ]
)
