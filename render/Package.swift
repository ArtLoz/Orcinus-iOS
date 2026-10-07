// swift-tools-version: 6.2
// The Android version's :render modules. RenderScene is :render:scene, the
// plate's 3D view on OpenGL ES 3.0: the surface it draws on (OrcaGLView, the
// counterpart of Android's GLSurfaceView with its GL thread), the scene, the
// camera, the gizmos and the renderer. RenderGCode is :render:gcode, the
// sliced toolpaths drawn by OrcaSlicer's libvgcode.
import PackageDescription

// OpenGL ES is deprecated since iOS 12, which every call of it says; the app
// silences it the same way (OTHER_SWIFT_FLAGS in project.yml).
let glesSettings: [SwiftSetting] = [.unsafeFlags(["-Xcc", "-DGLES_SILENCE_DEPRECATION"])]

let package = Package(
    name: "render",
    platforms: [.iOS(.v18)],
    products: [
        .library(name: "RenderScene", targets: ["RenderScene"]),
        .library(name: "RenderGCode", targets: ["RenderGCode"]),
    ],
    dependencies: [
        .package(path: "../core"),
        .package(path: "../slicing"),
    ],
    targets: [
        // OrcaSlicer's shaders in OpenGL ES 3.0, from scripts/convert-orca-shaders.py.
        .target(
            name: "RenderScene",
            dependencies: [
                .product(name: "CoreModel", package: "core"),
                .product(name: "CoreConcurrency", package: "core"),
                .product(name: "CoreDesignSystem", package: "core"),
            ],
            path: "scene",
            exclude: ["Tests"],
            sources: ["Sources"],
            resources: [.copy("Resources/shaders")],
            swiftSettings: glesSettings
        ),
        .testTarget(
            name: "RenderSceneTests",
            dependencies: ["RenderScene", .product(name: "CoreModel", package: "core")],
            path: "scene/Tests"
        ),
        .target(
            name: "RenderGCode",
            dependencies: ["RenderScene", .product(name: "NativeBridge", package: "slicing")],
            path: "gcode/Sources",
            swiftSettings: glesSettings
        ),
    ]
)
