// swift-tools-version: 6.2
// The Android version's :feature modules: the workspace's tabs (Home, Prepare,
// Preview, Device, Project), its sidebar, and the pages over it. Each ports
// its Kotlin module's view models and draws its screens in SwiftUI; its
// strings come from the Android module's strings.xml (scripts/generate-strings.py),
// and the pictures it copies from OrcaSlicer's web pages, as Home and Project
// do, from scripts/generate-orca-icons.py.
import PackageDescription

let features: [(name: String, path: String)] = [
    ("FeatureAbout", "about"),
    ("FeatureDevice", "device"),
    ("FeatureHome", "home"),
    ("FeatureObjectTable", "objecttable"),
    ("FeaturePreferences", "preferences"),
    ("FeaturePrepare", "prepare"),
    ("FeaturePreview", "preview"),
    ("FeatureProject", "project"),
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
        .package(path: "../domain"),
        .package(path: "../render"),
    ],
    targets: features.map { feature in
        .target(
            name: feature.name,
            // What the Android feature modules use: the model, the domain's use
            // cases, the design system and the shared UI, and the 3D view.
            dependencies: [
                .product(name: "CoreModel", package: "core"),
                .product(name: "CoreConcurrency", package: "core"),
                .product(name: "CoreDesignSystem", package: "core"),
                .product(name: "CoreUI", package: "core"),
                .product(name: "Domain", package: "domain"),
                .product(name: "RenderScene", package: "render"),
                .product(name: "RenderGCode", package: "render"),
            ],
            path: feature.path,
            sources: ["Sources"],
            resources: [.process("Resources")]
        )
    } + [
        // :feature:preview's tests (LegendFormatTest, GcodeWindowTest).
        .testTarget(name: "FeaturePreviewTests", dependencies: ["FeaturePreview"], path: "preview/Tests"),
    ]
)

// :feature:about's tests (LicenseParagraphsTest), beside its sources.
package.targets.first { $0.name == "FeatureAbout" }?.exclude.append("Tests")
package.targets.append(
    .testTarget(name: "FeatureAboutTests", dependencies: ["FeatureAbout"], path: "about/Tests")
)

// :feature:setup's tests, beside its sources.
package.targets.first { $0.name == "FeatureSetup" }?.exclude.append("Tests")
package.targets.append(
    .testTarget(
        name: "FeatureSetupTests",
        dependencies: ["FeatureSetup", .product(name: "CoreModel", package: "core")],
        path: "setup/Tests"
    )
)

// The Kotlin tests of :feature:sidebar.
package.targets.append(
    .testTarget(
        name: "FeatureSidebarTests",
        dependencies: ["FeatureSidebar", .product(name: "CoreModel", package: "core")],
        path: "sidebar/Tests"
    )
)
