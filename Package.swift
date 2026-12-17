// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Trackheart",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "PulseKit", targets: ["PulseKit"]),
    ],
    targets: [
        // Loads Apple's private MultitouchSupport framework, the only way to read raw trackpad force.
        .target(name: "CMultitouch"),
        // Signal processing. No UI and no hardware access, so it can be tested anywhere.
        .target(name: "PulseKit"),
        .executableTarget(name: "Trackheart", dependencies: ["CMultitouch", "PulseKit"]),
        .testTarget(name: "PulseKitTests", dependencies: ["PulseKit"]),
    ]
)
