// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ChameoCore",
    platforms: [.iOS(.v18), .macOS(.v26)],
    products: [.library(name: "ChameoCore", targets: ["ChameoCore"])],
    targets: [
        .target(name: "ChameoCore"),
        .testTarget(name: "ChameoCoreTests", dependencies: ["ChameoCore"])
    ],
    swiftLanguageModes: [.v5]
)
