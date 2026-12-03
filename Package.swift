// swift-tools-version: 5.9
import PackageDescription

// Remote consumers can pin this repository without copying either implementation.
// The nested manifests remain usable for focused SDK and adapter development.
let package = Package(
    name: "ITorahSettings",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SharedSettingsKit", targets: ["SharedSettingsKit"]),
        .library(name: "ITorahSharedAccountAdapter", targets: ["ITorahSharedAccountAdapter"])
    ],
    targets: [
        .target(
            name: "SharedSettingsKit",
            path: "SharedSettingsKit/Sources/SharedSettingsKit"
        ),
        .target(
            name: "ITorahSharedAccountAdapter",
            dependencies: ["SharedSettingsKit"],
            path: "Integrations/ITorahSharedAccountAdapter/Sources/ITorahSharedAccountAdapter"
        ),
        .testTarget(
            name: "SharedSettingsKitTests",
            dependencies: ["SharedSettingsKit"],
            path: "SharedSettingsKit/Tests/SharedSettingsKitTests"
        ),
        .testTarget(
            name: "ITorahSharedAccountAdapterTests",
            dependencies: ["ITorahSharedAccountAdapter", "SharedSettingsKit"],
            path: "Integrations/ITorahSharedAccountAdapter/Tests/ITorahSharedAccountAdapterTests"
        )
    ]
)
