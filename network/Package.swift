// swift-tools-version: 6.2
// The Android version's :network modules. NetworkPrintHost is
// :network:printhost: the requests OrcaSlicer's print hosts make of a
// printer and of the cloud (PrintHost::upload, test, the logins), the console
// of a printer's board, and the discovery of printers on the local network.
// Like the Kotlin module it knows only CoreModel; it is built on Foundation,
// URLSession and Network.framework, without UIKit, so it builds and tests on
// the Mac (swift test).
import PackageDescription

let package = Package(
    name: "network",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "NetworkPrintHost", targets: ["NetworkPrintHost"]),
    ],
    dependencies: [
        .package(path: "../core"),
    ],
    targets: [
        .target(
            name: "NetworkPrintHost",
            dependencies: [.product(name: "CoreModel", package: "core")],
            path: "printhost/Sources"
        ),
        .testTarget(
            name: "NetworkPrintHostTests",
            dependencies: ["NetworkPrintHost", .product(name: "CoreModel", package: "core")],
            path: "printhost/Tests"
        ),
    ]
)
