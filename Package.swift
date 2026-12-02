// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "DockAdd",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "DockAdd", path: "Sources/DockAdd")
    ]
)
