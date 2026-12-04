// swift-tools-version:6.0
import PackageDescription

// Quick Create — a menu bar utility that creates files in the folder you're viewing.
// No third-party dependencies: only Apple system frameworks (AppKit, SwiftUI, Carbon
// hot keys, CoreGraphics, UniformTypeIdentifiers, ServiceManagement).
let package = Package(
    name: "QuickCreate",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "QuickCreateCore"),
        .executableTarget(name: "QuickCreate", dependencies: ["QuickCreateCore"]),
        .testTarget(name: "QuickCreateCoreTests", dependencies: ["QuickCreateCore"]),
    ],
    swiftLanguageModes: [.v5]
)
