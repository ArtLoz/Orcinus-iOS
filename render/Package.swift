// swift-tools-version: 6.2
// The Android version's :render modules. RenderScene is :render:scene, the
// plate's 3D view on OpenGL ES 3.0: so far the surface it draws on (OrcaGLView,
// the counterpart of Android's GLSurfaceView with its GL thread). RenderGCode is
// :render:gcode, the sliced toolpaths drawn by OrcaSlicer's libvgcode.
import PackageDescription

let package = Package(
    name: "render",
    platforms: [.iOS(.v18)],
    products: [
        .library(name: "RenderScene", targets: ["RenderScene"]),
        .library(name: "RenderGCode", targets: ["RenderGCode"]),
    ],
    dependencies: [
        .package(path: "../slicing"),
    ],
    targets: [
        // OrcaSlicer's shaders in OpenGL ES 3.0, from scripts/convert-orca-shaders.py.
        .target(
            name: "RenderScene",
            path: "scene",
            exclude: ["Tests"],
            sources: ["Sources"],
            resources: [.copy("Resources/shaders")]
        ),
        .testTarget(name: "RenderSceneTests", dependencies: ["RenderScene"], path: "scene/Tests"),
        .target(
            name: "RenderGCode",
            dependencies: ["RenderScene", .product(name: "NativeBridge", package: "slicing")],
            path: "gcode/Sources"
        ),
    ]
)
