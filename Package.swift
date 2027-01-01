// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ChargeCore",
    products: [.library(name: "ChargeCore", targets: ["ChargeCore"])],
    targets: [
        .target(name: "ChargeCore", path: "Core"),
        .testTarget(name: "ChargeCoreTests", dependencies: ["ChargeCore"], path: "Tests")
    ]
)
