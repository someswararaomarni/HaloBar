// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "BudsBar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "BudsBar",
            path: "Sources/BudsBar",
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications"),
            ]
        ),
        .testTarget(
            name: "BudsBarTests",
            dependencies: ["BudsBar"],
            path: "Tests/BudsBarTests"
        ),
    ]
)
