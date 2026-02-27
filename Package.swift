// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "picpi",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "PicPi", targets: ["PicPi"])
    ],
    targets: [
        .executableTarget(
            name: "PicPi",
            path: "Sources/OSSMenuBar"
        )
    ]
)
