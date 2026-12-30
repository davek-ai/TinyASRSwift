// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TinyASRSwift",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "TinyASRSwift",
            targets: ["TinyASRSwift"]
        ),
    ],
    targets: [
        .binaryTarget(
            name: "CTinyASR",
            path: "Frameworks/CTinyASR.xcframework"
        ),
        .target(
            name: "TinyASRSwift",
            dependencies: ["CTinyASR"],
            linkerSettings: [
                .linkedLibrary("z"),
            ]
        ),
        .testTarget(
            name: "TinyASRSwiftTests",
            dependencies: ["TinyASRSwift"]
        ),
    ]
)
