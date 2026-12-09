// swift-tools-version: 6.2
import PackageDescription

// Module boundaries are documented in docs/ARCHITECTURE.md §2.
// Dependencies may only point "down" the layer stack.

// Warnings are treated as errors by Tools/build.sh and Tools/test.sh (SWIFT_TREAT_WARNINGS_AS_ERRORS=YES).
// It is not set here because Xcode builds package dependencies of the app with -suppress-warnings,
// which conflicts with -warnings-as-errors.
let strictSettings: [SwiftSetting] = []

let package = Package(
    name: "FotoKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "EditModel", targets: ["EditModel"]),
        .library(name: "MediaIO", targets: ["MediaIO"]),
        .library(name: "Masking", targets: ["Masking"]),
        .library(name: "RenderEngine", targets: ["RenderEngine"]),
        .library(name: "Library", targets: ["Library"]),
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
        .library(name: "EditorUI", targets: ["EditorUI"]),
        .library(name: "LibraryUI", targets: ["LibraryUI"]),
    ],
    targets: [
        // MARK: Model
        .target(
            name: "EditModel",
            resources: [.process("Resources")],
            swiftSettings: strictSettings
        ),

        // MARK: Services
        .target(
            name: "MediaIO",
            dependencies: ["EditModel"],
            resources: [.process("Resources")],
            swiftSettings: strictSettings
        ),
        .target(
            name: "Masking",
            dependencies: ["EditModel"],
            swiftSettings: strictSettings
        ),
        .target(
            name: "RenderEngine",
            dependencies: ["EditModel", "MediaIO", "Masking"],
            // Metal kernel sources are shipped as resources and compiled at runtime (ADR-008).
            resources: [.copy("Shaders")],
            swiftSettings: strictSettings
        ),
        .target(
            name: "Library",
            dependencies: ["EditModel", "MediaIO"],
            resources: [.process("Resources")],
            swiftSettings: strictSettings
        ),

        // MARK: UI
        .target(
            name: "DesignSystem",
            swiftSettings: strictSettings
        ),
        .target(
            name: "EditorUI",
            dependencies: ["EditModel", "MediaIO", "RenderEngine", "Masking", "DesignSystem"],
            resources: [.process("Resources")],
            swiftSettings: strictSettings
        ),
        .target(
            name: "LibraryUI",
            dependencies: ["Library", "MediaIO", "RenderEngine", "EditModel", "DesignSystem"],
            resources: [.process("Resources")],
            swiftSettings: strictSettings
        ),

        // MARK: Tests
        .testTarget(name: "EditModelTests", dependencies: ["EditModel"]),
        .testTarget(name: "MediaIOTests", dependencies: ["MediaIO"]),
        .testTarget(name: "RenderEngineTests", dependencies: ["RenderEngine", "MediaIO", "EditModel"]),
        .testTarget(name: "MaskingTests", dependencies: ["Masking", "EditModel"]),
        .testTarget(name: "LibraryTests", dependencies: ["Library", "MediaIO", "EditModel"]),
        .testTarget(name: "EditorUITests", dependencies: ["EditorUI", "EditModel", "MediaIO", "RenderEngine"]),
    ]
)
