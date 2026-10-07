// swift-tools-version: 6.2
// The Android version's :core modules. CoreModel is :core:model: immutable,
// platform-neutral value types, without UIKit, SwiftUI or C++.
// CoreConcurrency is what Kotlin's coroutines give the Android version and
// Swift does not: StateFlow, the application scope, a suspending lock and
// waiting for the user's answer. Both run their tests on the Mac (swift test).
import PackageDescription

let package = Package(
    name: "core",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "CoreModel", targets: ["CoreModel"]),
        .library(name: "CoreConcurrency", targets: ["CoreConcurrency"]),
    ],
    targets: [
        .target(name: "CoreModel", path: "model/Sources"),
        .target(name: "CoreConcurrency", path: "concurrency/Sources"),
        .testTarget(name: "CoreConcurrencyTests", dependencies: ["CoreConcurrency"], path: "concurrency/Tests"),
    ]
)
