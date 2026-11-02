// swift-tools-version: 6.2
// The Android version's :slicing modules.
//
// SlicingAPI is :slicing:api, the engine's ports. :slicing:native is two
// modules, as its Kotlin is two layers: NativeBridge (NativeBindings.kt with
// the JNI bridge) is the only module that sees C++. It imports OrcaEngine, the
// engine and its facade (built by engine/, packaged into
// Frameworks/OrcaEngine.xcframework by scripts/package-engine.sh), and offers
// the facade's calls with Swift values; `internal import` with library
// evolution keeps C++ out of the modules that import it. SlicingNative
// (NativeSlicerEngine.kt) implements the ports with them. The Android
// version's :slicing:service has no counterpart: iOS runs the engine in the
// app's own process.
import PackageDescription

let package = Package(
    name: "slicing",
    // macOS only for SlicingAPI, which builds and tests on the Mac like the other ports.
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "SlicingAPI", targets: ["SlicingAPI"]),
        .library(name: "SlicingNative", targets: ["SlicingNative"]),
        // The facade's calls, the G-code viewer for render's RenderGCode, and
        // the mesh tree and convex hull for its RenderScene.
        .library(name: "NativeBridge", targets: ["NativeBridge"]),
    ],
    dependencies: [
        .package(path: "../core"),
    ],
    targets: [
        .target(
            name: "SlicingAPI",
            dependencies: [.product(name: "CoreModel", package: "core")],
            path: "api/Sources"
        ),
        .binaryTarget(name: "OrcaEngine", path: "Frameworks/OrcaEngine.xcframework"),
        .target(
            name: "NativeBridge",
            dependencies: ["OrcaEngine"],
            path: "native/Sources/NativeBridge",
            swiftSettings: [
                .interoperabilityMode(.Cxx),
                .unsafeFlags(["-enable-library-evolution"]),
            ]
        ),
        .target(
            name: "SlicingNative",
            dependencies: ["SlicingAPI", "NativeBridge", .product(name: "CoreModel", package: "core")],
            path: "native/Sources/SlicingNative"
        ),
        .testTarget(
            name: "SlicingNativeTests",
            dependencies: ["SlicingNative", "SlicingAPI", .product(name: "CoreModel", package: "core")],
            path: "native/Tests/SlicingNativeTests"
        ),
    ],
    cxxLanguageStandard: .cxx17
)
