// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SplashTime",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "SplashTime",
            path: "SplashTime",
            exclude: ["AppIcon.icns", "Info.plist", "SplashTime.entitlements"]
        ),
        .testTarget(name: "SplashTimeTests", dependencies: ["SplashTime"]),
    ]
)
