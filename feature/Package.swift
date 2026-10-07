// swift-tools-version: 6.2
// The Android version's :feature modules: the workspace's tabs (Home, Prepare,
// Preview, Device, Project), its sidebar, and the pages over it. Each ports
// its Kotlin module's view models and draws its screens in SwiftUI; its
// strings come from the Android module's strings.xml (scripts/generate-strings.py).
import PackageDescription

let features: [(name: String, path: String)] = [
    ("FeatureAbout", "about"),
    ("FeatureDevice", "device"),
    ("FeatureObjectTable", "objecttable"),
    ("FeaturePreferences", "preferences"),
    ("FeaturePrepare", "prepare"),
    ("FeaturePreview", "preview"),
    ("FeatureSettings", "settings"),
    ("FeatureSetup", "setup"),
    ("FeatureSidebar", "sidebar"),
]

let package = Package(
    name: "feature",
    defaultLocalization: "en",
    platforms: [.iOS(.v18)],
    products: features.map { .library(name: $0.name, targets: [$0.name]) },
    dependencies: [
        .package(path: "../core"),
    ],
    targets: features.map { feature in
        .target(
            name: feature.name,
            dependencies: [
                .product(name: "CoreModel", package: "core"),
                .product(name: "CoreDesignSystem", package: "core"),
                .product(name: "CoreUI", package: "core"),
            ],
            path: feature.path,
            sources: ["Sources"],
            resources: [.process("Resources")]
        )
    }
)
