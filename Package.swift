// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Umami",
    platforms: [.iOS(.v15), .macOS(.v12), .tvOS(.v15), .watchOS(.v9)],
    products: [
        .library(name: "UmamiCrashes", targets: ["UmamiCrashes"]),
        .library(name: "Umami", targets: ["Umami"]),
        .library(name: "UmamiCore", targets: ["UmamiCore"]),
    ],
    targets: [
        .target(name: "UmamiCrashes"),
        .target(name: "Umami", dependencies: ["UmamiCrashes"], resources: [.process("PrivacyInfo.xcprivacy")]),
        .target(name: "UmamiCore", resources: [.process("PrivacyInfo.xcprivacy")]),
        .testTarget(name: "UmamiCoreTests", dependencies: ["UmamiCore"]),
        .testTarget(name: "UmamiTests", dependencies: ["Umami", "UmamiCrashes"]),
    ]
)
