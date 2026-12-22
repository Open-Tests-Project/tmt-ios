// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TMTCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "TMTCore", targets: ["TMTCore"]),
    ],
    dependencies: [
        .package(path: "../OpenTestsKit"),
    ],
    targets: [
        .target(
            name: "TMTCore",
            dependencies: ["OpenTestsKit"],
            resources: [.process("Definitions")]
        ),
        .testTarget(
            name: "TMTCoreTests",
            dependencies: ["TMTCore"],
            resources: [.process("Resources")]
        ),
    ]
)
