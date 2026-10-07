// swift-tools-version: 6.2
// The Android version's :storage modules. StorageAPI is :storage:api, the
// ports of the files and documents the app keeps: the scene's geometry, the
// G-code, the project's backup and information, and the documents the user
// picks. Like the other ports it knows only CoreModel, so it builds and tests
// on the Mac (swift test). :storage:android's adapters come as StorageApple.
import PackageDescription

let package = Package(
    name: "storage",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "StorageAPI", targets: ["StorageAPI"]),
    ],
    dependencies: [
        .package(path: "../core"),
    ],
    targets: [
        .target(
            name: "StorageAPI",
            dependencies: [.product(name: "CoreModel", package: "core")],
            path: "api/Sources"
        ),
    ]
)
