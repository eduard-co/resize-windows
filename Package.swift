// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ResizeWindows",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ResizeWindows", targets: ["ResizeWindows"]),
    ],
    targets: [
        .target(name: "ResizeWindowsCore"),
        .executableTarget(name: "ResizeWindows", dependencies: ["ResizeWindowsCore"]),
        .testTarget(name: "ResizeWindowsCoreTests", dependencies: ["ResizeWindowsCore"]),
    ]
)
