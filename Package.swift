// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "HaloBar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "HaloBar",
            path: "Sources/HaloBar",
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications"),
            ]
        ),
        .testTarget(
            name: "HaloBarTests",
            dependencies: ["HaloBar"],
            path: "Tests/HaloBarTests"
        ),
    ]
)
