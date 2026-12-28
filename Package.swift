// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "DocFlow",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "DocFlow", targets: ["DocFlow"])],
    targets: [
        .systemLibrary(name: "CArchive"),
        .target(name: "DocFlowCore", dependencies: ["CArchive"]),
        .executableTarget(name: "DocFlow", dependencies: ["DocFlowCore"]),
        .testTarget(name: "DocFlowCoreTests", dependencies: ["DocFlowCore"])
    ]
)
