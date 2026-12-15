// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OrreryKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "OrreryKit", targets: ["OrreryKit"])],
    targets: [
        .target(name: "OrreryKit"),
        .testTarget(name: "OrreryKitTests", dependencies: ["OrreryKit"], resources: [.copy("web.json")]),
    ]
)
