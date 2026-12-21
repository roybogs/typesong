// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Typesong",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Typesong", path: "Sources/Typesong"),
        // The shared contract cases in Tests/contract, run against the Mac host (the Rust host runs the same files).
        .testTarget(name: "TypesongTests", dependencies: ["Typesong"], path: "Tests/TypesongTests")
    ]
)
