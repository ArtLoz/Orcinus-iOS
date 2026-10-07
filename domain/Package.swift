// swift-tools-version: 6.2
// The Android version's :domain: the use cases of the plate, the presets, the
// projects and the printers, over the ports of SlicingAPI and StorageAPI.
// Like the ports it knows no UIKit and no engine, so it builds and tests on
// the Mac (swift test), as its Kotlin tests run on the JVM.
import PackageDescription

let package = Package(
    name: "domain",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "Domain", targets: ["Domain"]),
    ],
    dependencies: [
        .package(path: "../core"),
        .package(path: "../slicing"),
        .package(path: "../storage"),
    ],
    targets: [
        .target(
            name: "Domain",
            dependencies: [
                .product(name: "CoreModel", package: "core"),
                .product(name: "CoreConcurrency", package: "core"),
                .product(name: "SlicingAPI", package: "slicing"),
                .product(name: "StorageAPI", package: "storage"),
            ],
            path: "Sources"
        ),
        .testTarget(
            name: "DomainTests",
            dependencies: [
                "Domain",
                .product(name: "CoreModel", package: "core"),
                .product(name: "CoreConcurrency", package: "core"),
                .product(name: "SlicingAPI", package: "slicing"),
                .product(name: "StorageAPI", package: "storage"),
            ],
            path: "Tests"
        ),
    ]
)
