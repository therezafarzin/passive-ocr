// swift-tools-version:5.9
// Package used to run the pure-logic unit tests (`swift test`) on macOS or Linux.
// The Xcode app target compiles the same files directly (see PassiveOCR.xcodeproj).
import PackageDescription

let package = Package(
    name: "PassiveOCRCore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "PassiveOCRCore", targets: ["PassiveOCRCore"])],
    targets: [
        .target(name: "PassiveOCRCore", path: "Sources/PassiveOCRCore"),
        .testTarget(name: "PassiveOCRCoreTests", dependencies: ["PassiveOCRCore"], path: "Tests/PassiveOCRCoreTests"),
    ],
    swiftLanguageVersions: [.v5]
)
