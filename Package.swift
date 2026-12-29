// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Tug",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Tug"),
        .testTarget(name: "TugTests", dependencies: ["Tug"]),
    ]
)
