// swift-tools-version: 6.2
// The Android version's :data modules: DataPlate is :data:plate, the
// repository the plate lives in. :data:notices, the licence notices of the
// About page, comes with that page.
import PackageDescription

let package = Package(
    name: "data",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "DataPlate", targets: ["DataPlate"]),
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
    ]
)
