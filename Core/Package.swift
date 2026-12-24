// swift-tools-version: 6.2
import PackageDescription

let settings: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "Core",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "Domain", targets: ["Domain"]),
        .library(name: "Backend", targets: ["Backend"]),
        .library(name: "Guidance", targets: ["Guidance"]),
    ],
    dependencies: [
        // Without its optional parts (field masks, delimited streams): nothing here uses them.
        .package(url: "https://github.com/apple/swift-protobuf.git", from: "1.44.0", traits: [])
    ],
    targets: [
        .target(name: "Domain", swiftSettings: settings),
        .target(
            name: "Backend",
            dependencies: ["Domain", .product(name: "SwiftProtobuf", package: "swift-protobuf")],
            swiftSettings: settings
        ),
        .target(name: "Guidance", dependencies: ["Domain"], swiftSettings: settings),
        .testTarget(
            name: "BackendTests",
            dependencies: ["Backend", "Domain", .product(name: "SwiftProtobuf", package: "swift-protobuf")],
            resources: [.copy("Recorded")],
            swiftSettings: settings
        ),
        .testTarget(
            name: "GuidanceTests",
            dependencies: ["Guidance", "Domain"],
            resources: [.copy("Plans")],
            swiftSettings: settings
        ),
    ]
)
