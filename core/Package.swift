// swift-tools-version: 6.2
// The Android version's :core modules. CoreModel is :core:model: immutable,
// platform-neutral value types, without UIKit, SwiftUI or C++.
import PackageDescription

let package = Package(
    name: "core",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "CoreModel", targets: ["CoreModel"]),
    ],
    targets: [
        .target(name: "CoreModel", path: "model/Sources"),
    ]
)
