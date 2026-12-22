// swift-tools-version: 5.9
import PackageDescription

// 纯逻辑核心：链接解析与导航分类。不依赖 UIKit/WebKit，可在 macOS 上直接 `swift test`。
let package = Package(
    name: "ZCodeRemoteCore",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "ZCodeRemoteCore", targets: ["ZCodeRemoteCore"])
    ],
    targets: [
        .target(name: "ZCodeRemoteCore"),
        .testTarget(name: "ZCodeRemoteCoreTests", dependencies: ["ZCodeRemoteCore"])
    ]
)
