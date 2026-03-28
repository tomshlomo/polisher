// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "polisher",
    platforms: [
        .macOS(.v15),
    ],
    products: [
        .executable(name: "polisher", targets: ["Polisher"]),
    ],
    targets: [
        .executableTarget(
            name: "Polisher"
        ),
        .testTarget(
            name: "PolisherTests",
            dependencies: ["Polisher"]
        ),
    ]
)
