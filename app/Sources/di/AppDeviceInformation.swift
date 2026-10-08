// Port of :app di/AppDeviceInformation.kt of the Android version.

import Darwin
import Domain
import Foundation
import MarketplaceKit
import OpenGLES
import UIKit

/// The phone as TroubleshootDialog tells of a computer: its Android release,
/// system on a chip, memory, OpenGL ES renderer and screens, and what
/// installed the app.
///
/// iOS: DeviceDetails keeps the Android version's fields, which take what
/// iOS has in their place: the iOS release, with its major version for the API
/// level; Apple and the model identifier ("iPhone16,2"); the chip as sysctl
/// names it; the screens of the app's scenes; Dynamic Type's text size; and
/// the distributor MarketplaceKit names.
///
/// DeviceInformation is a function: [port] is describe().
final class AppDeviceInformation: Sendable {
    func describe() async -> DeviceDetails {
        let memory = ProcessInfo.processInfo.physicalMemory
        let gl = glStrings()
        let (release, displays, fontScale) = await MainActor.run { (UIDevice.current.systemVersion, Self.displays(), Self.fontScale()) }
        return DeviceDetails(
            androidRelease: release,
            apiLevel: ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
            manufacturer: Self.manufacturer,
            model: model(),
            processor: processor(),
            abi: Self.abi,
            memoryBytes: Int64(memory),
            renderer: gl?.0,
            shadingLanguage: gl?.1,
            displays: displays,
            fontScale: fontScale,
            packageType: await packageType()
        )
    }

    /// The port.
    var port: DeviceInformation {
        { await self.describe() }
    }

    /// Build.MODEL: the model identifier, "iPhone16,2"; in the simulator, the one it simulates.
    private func model() -> String {
        ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? Self.sysctl("hw.machine") ?? ""
    }

    /// GetCPUinfo(): the chip, as the system names it where it does; the hardware's name otherwise.
    private func processor() -> String {
        (Self.sysctl("machdep.cpu.brand_string") ?? Self.sysctl("hw.model") ?? "").trimmingCharacters(in: .whitespaces)
    }

    /// GetMONinfo(): every screen in its current mode, with the factor it scales the app by.
    @MainActor
    private static func displays() -> [DisplayDetails] {
        var seen = Set<ObjectIdentifier>()
        return UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.screen }
            .filter { seen.insert(ObjectIdentifier($0)).inserted }
            .map { screen in DisplayDetails(width: Int(screen.nativeBounds.width), height: Int(screen.nativeBounds.height), scale: Float(screen.scale)) }
    }

    /// Configuration.fontScale: the text size the user chose, as a factor of the normal one.
    @MainActor
    private static func fontScale() -> Float {
        let traits = UITraitCollection(preferredContentSizeCategory: UIApplication.shared.preferredContentSizeCategory)
        return Float(UIFontMetrics.default.scaledValue(for: 1, compatibleWith: traits))
    }

    /// GetPackageType(): "Local Build" for a debug build, otherwise the distributor that installed the app.
    private func packageType() async -> String {
        if Self.debugBuild { return Self.localBuild }
        guard let distributor = try? await AppDistributor.current else { return Self.unknown }
        switch distributor {
        case .appStore: return "App Store"
        case .testFlight: return "TestFlight"
        case .marketplace(let marketplace): return marketplace
        case .web: return "Web"
        case .other: return Self.unknown
        @unknown default: return Self.unknown
        }
    }

    /// GetGPUinfo(): the renderer and shading language of an OpenGL ES 3
    /// context made for the question and let go after it; null when none
    /// could be made. The thread gets back the context it had current.
    ///
    /// iOS ends an app that uses OpenGL ES in the background; the Troubleshoot
    /// Center and the Network Test ask while they are on the screen.
    private func glStrings() -> (String, String)? {
        guard let context = EAGLContext(api: .openGLES3) else { return nil }
        let previous = EAGLContext.current()
        defer { EAGLContext.setCurrent(previous) }
        guard EAGLContext.setCurrent(context), let renderer = glGetString(GLenum(GL_RENDERER)) else { return nil }
        let shadingLanguage = glGetString(GLenum(GL_SHADING_LANGUAGE_VERSION))
        return (String(cString: renderer), shadingLanguage.map { String(cString: $0) } ?? "")
    }

    /// sysctlbyname() of a text; null where the system has no such name.
    private static func sysctl(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var value = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        let text = String(decoding: value.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return text.isEmpty ? nil : text
    }

    // ApplicationInfo.FLAG_DEBUGGABLE: a debug build.
    #if DEBUG
    private static let debugBuild = true
    #else
    private static let debugBuild = false
    #endif

    private static let manufacturer = "Apple"

    // Build.SUPPORTED_ABIS: the architecture the app runs as.
    #if arch(arm64)
    private static let abi = "arm64"
    #elseif arch(x86_64)
    private static let abi = "x86_64"
    #else
    private static let abi = ""
    #endif

    // The companion object.

    // TroubleshootDialog::GetPackageType()'s name for a build of one's own.
    private static let localBuild = "Local Build"
    private static let unknown = "Unknown"
}
