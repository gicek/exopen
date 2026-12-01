// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ExopenKit",
    platforms: [.macOS(.v14)],
    products: [
        // Pure logic: the app catalog, settings, templates, requests and launch planning. No AppKit.
        .library(name: "ExopenCore", targets: ["ExopenCore"]),
        // The macOS side: locating apps, carrying out launch plans, reading Finder, icons.
        .library(name: "ExopenPlatform", targets: ["ExopenPlatform"]),
    ],
    targets: [
        .target(name: "ExopenCore"),
        .target(name: "ExopenPlatform", dependencies: ["ExopenCore"]),
        .testTarget(name: "ExopenCoreTests", dependencies: ["ExopenCore"]),
    ]
)
