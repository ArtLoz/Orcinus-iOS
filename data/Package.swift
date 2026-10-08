// swift-tools-version: 6.2
// The Android version's :data modules: DataPlate is :data:plate, the
// repository the plate lives in. DataNotices is :data:notices, the licence
// notices of the About page, with the definitions of the app's components
// that scripts/update-notices.py writes into its resources.
import PackageDescription

let package = Package(
    name: "data",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "DataPlate", targets: ["DataPlate"]),
        .library(name: "DataNotices", targets: ["DataNotices"]),
    ],
    dependencies: [
        .package(path: "../core"),
        .package(path: "../domain"),
    ],
    targets: [
        .target(
            name: "DataPlate",
            dependencies: [
                .product(name: "CoreModel", package: "core"),
                .product(name: "CoreConcurrency", package: "core"),
                .product(name: "Domain", package: "domain"),
            ],
            path: "plate/Sources"
        ),
        .target(
            name: "DataNotices",
            dependencies: [
                .product(name: "CoreModel", package: "core"),
                .product(name: "CoreConcurrency", package: "core"),
                .product(name: "Domain", package: "domain"),
            ],
            path: "notices",
            exclude: ["Tests"],
            sources: ["Sources"],
            resources: [.copy("Resources/aboutlibraries.json")]
        ),
        // :data:notices's tests (AboutLibrariesNoticeCatalogTest).
        .testTarget(
            name: "DataNoticesTests",
            dependencies: ["DataNotices", .product(name: "CoreModel", package: "core")],
            path: "notices/Tests"
        ),
    ]
)
