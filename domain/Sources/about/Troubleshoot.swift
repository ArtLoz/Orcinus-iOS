import CoreModel
import Foundation
import SlicingAPI

/// Port: the phone, where TroubleshootDialog tells of the computer
/// (GetOSinfo(), GetPackageType(), GetCPUinfo(), GetRAMinfo(), GetGPUinfo()
/// and GetMONinfo()).
public typealias DeviceInformation = @Sendable () async -> DeviceDetails

/// What [DeviceInformation] finds.
///
/// iOS: the app fills the Android version's fields with what iOS has in their
/// place (AppDeviceInformation): the iOS version and its major version, Apple
/// and the model identifier ("iPhone16,2"), and so on.
public struct DeviceDetails: Hashable, Sendable {
    /// The Android release and its API level.
    public var androidRelease: String
    public var apiLevel: Int
    public var manufacturer: String
    public var model: String
    /// The system on a chip, and the ABI the app runs as.
    public var processor: String
    public var abi: String
    public var memoryBytes: Int64
    /// The OpenGL ES renderer and its shading language; null when no context could be made.
    public var renderer: String?
    public var shadingLanguage: String?
    public var displays: [DisplayDetails]
    /// The font size the user chose, as a factor of the normal one.
    public var fontScale: Float
    /// GetPackageType(): "Local Build" for a debuggable build, otherwise the app that installed this one.
    public var packageType: String

    public init(
        androidRelease: String,
        apiLevel: Int,
        manufacturer: String,
        model: String,
        processor: String,
        abi: String,
        memoryBytes: Int64,
        renderer: String?,
        shadingLanguage: String?,
        displays: [DisplayDetails],
        fontScale: Float,
        packageType: String
    ) {
        self.androidRelease = androidRelease
        self.apiLevel = apiLevel
        self.manufacturer = manufacturer
        self.model = model
        self.processor = processor
        self.abi = abi
        self.memoryBytes = memoryBytes
        self.renderer = renderer
        self.shadingLanguage = shadingLanguage
        self.displays = displays
        self.fontScale = fontScale
        self.packageType = packageType
    }
}

/// A screen in pixels, and the factor its density scales the app by.
public struct DisplayDetails: Hashable, Sendable {
    public var width: Int
    public var height: Int
    public var scale: Float

    public init(width: Int, height: Int, scale: Float) {
        self.width = width
        self.height = height
        self.scale = scale
    }
}

/// Port: the files of the Troubleshoot Center. On a phone OrcaSlicer's log
/// goes to logcat, so the session's log is what logcat keeps of the app.
public protocol TroubleshootFiles: Sendable {
    /// ExportAsJson(): [text] into [document]; false when it could not be written.
    func writeText(text: String, document: ExternalDocumentReference) async -> Bool

    /// PackAll()'s SaveAsZip(): the session's log and, when there is one, the
    /// project's document [project] under its name, zipped into [document];
    /// false when either could not be read or the archive written.
    func pack(document: ExternalDocumentReference, project: ExternalDocumentReference?) async -> Bool
}

/// TroubleshootDialog's system information: the lines beside its logo
/// (sys_info_lines()), and GetSysInfoAll(), which its Copy puts on the
/// clipboard. [build] is the commit of the OrcaSlicer release [engine] the
/// engine is built from, which the button under the version opens.
public struct SystemInformation: Hashable, Sendable {
    public var version: String
    public var engine: String
    public var build: String?
    public var buildUrl: String?
    /// sys_info_lines(true)
    public var lines: [String]
    /// sys_info_lines(false): GetOStype() alone.
    public var osType: String
    /// GetSysInfoAll()
    public var text: String

    public init(version: String, engine: String, build: String?, buildUrl: String?, lines: [String], osType: String, text: String) {
        self.version = version
        self.engine = engine
        self.build = build
        self.buildUrl = buildUrl
        self.lines = lines
        self.osType = osType
        self.text = text
    }
}

/// What PackAll() asks before its file dialog.
public enum PackQuestion: Hashable, Sendable, CaseIterable {
    case none

    /// "The current project has unsaved changes, save it before continue?"
    case saveChanges

    /// "No project file on current session. Only logs will be included to package"
    case noProject
}

/// OrcaSlicer's Troubleshoot Center (GUI_App::troubleshoot()) on a phone: the
/// system information, the overview of the loaded profiles and the cleaning of
/// their cache, and the pack of the project and the session's log that a bug
/// report asks for.
public final class TroubleshootUseCase: Sendable {
    private let appInfo: AppInfo
    private let device: DeviceInformation
    private let engine: any Troubleshooting
    private let files: any TroubleshootFiles
    private let repository: any PlateRepository
    /// Plater::save_project() into the project's document; false when it could not be saved.
    private let saveProject: @Sendable (ExternalDocumentReference) async -> Bool
    // LocalDateTime::now in Kotlin: the time the app's time zone tells.
    private let now: @Sendable () -> Date

    public init(
        appInfo: AppInfo,
        device: @escaping DeviceInformation,
        engine: any Troubleshooting,
        files: any TroubleshootFiles,
        repository: any PlateRepository,
        saveProject: @escaping @Sendable (ExternalDocumentReference) async -> Bool,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.appInfo = appInfo
        self.device = device
        self.engine = engine
        self.files = files
        self.repository = repository
        self.saveProject = saveProject
        self.now = now
    }

    public func systemInformation() async -> SystemInformation { systemInformationOf(appInfo, await device()) }

    public func profilesOverview() async -> ProfilesOverview? { await engine.profilesOverview() }

    /// RebuildSystemProfiles() after its question; false when the cleaning could not be arranged.
    public func cleanSystemProfiles() async -> Bool { await engine.cleanSystemProfiles() }

    /// ExportAsJson(GetProfilesOverview(), "ProfilesOverview"): the name its file dialog offers.
    public let profilesOverviewName: String = "ProfilesOverview.json"

    /// "Export..." of "Loaded profiles overview": the overview as the engine has it now, into [document].
    public func exportProfilesOverview(_ document: ExternalDocumentReference) async -> Bool {
        guard let overview = await engine.profilesOverview() else { return false }
        return await files.writeText(text: overview.json, document: document)
    }

    /// PackAll(): a project with a file is saved first when it has unsaved changes; without one only the log goes.
    public func packQuestion() -> PackQuestion {
        let state = repository.state.value
        if state.project.document == nil { return .noProject }
        if !state.projectUpToDate { return .saveChanges }
        return .none
    }

    /// PackAll()'s Yes: save_project(), which the pack goes on after whatever came of it.
    public func saveProject() async {
        guard let document = repository.state.value.project.document else { return }
        // withContext(NonCancellable): the save runs to its end though the caller is cancelled.
        _ = await Task { await self.saveProject(document) }.value
    }

    /// "OrcaSlicer_PackedDebugInfo_" + GetTimestamp(), with the app's name.
    public func packName() -> String { "\(appInfo.name)_PackedDebugInfo_\(Self.timestamp.string(from: now())).zip" }

    /// ExportAsZip() of PackAll(): the session's log and the project's file into [document].
    public func pack(_ document: ExternalDocumentReference) async -> Bool {
        await files.pack(document: document, project: repository.state.value.project.document)
    }

    /// "Report issue": OrcaSlicer opens a bug report of its own tracker with
    /// the version and the system filled in. The app's issues belong to its
    /// own repository, whose new issue gets the system information as its
    /// text; null for a build without a public source.
    public func reportIssueUrl(_ information: SystemInformation) -> String? {
        guard let url = appInfo.sourceUrl else { return nil }
        let source = String(url.reversed().drop { $0 == "/" }.reversed())
        if source.isEmpty { return nil }
        return "\(source)/issues/new?body=" + urlEncode("```\n\(information.text)\n```")
    }

    // The companion object.

    // GetTimestamp(); computed rather than stored as in Kotlin: DateFormatter is not Sendable.
    private static var timestamp: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmm"
        return formatter
    }
}

/// The repository whose commits the button under the version opens, as the desktop dialog opens the build's commit.
private let orcaCommitUrl = "https://github.com/OrcaSlicer/OrcaSlicer/commit/"

/// GetOStype()
///
/// iOS: the system the app runs on, where the Android version's is Android.
private let osType = "iOS"

/// TroubleshootDialog's lines and GetSysInfoAll() for the app's [info] on the phone [device].
///
/// iOS: what an iOS user is asked for, in iOS's words: the iOS version, the
/// model identifier of the device ("iPhone16,2"), what installed the app and
/// the memory, under the app's version and the build of its engine. The
/// Android version also tells the API level, the manufacturer, the chip with
/// its ABI, the OpenGL ES renderer and the screens, which on iOS the model
/// identifier and the iOS version tell; they are left out.
func systemInformationOf(_ info: AppInfo, _ device: DeviceDetails) -> SystemInformation {
    let version = "\(info.name) \(info.version)"
    let build = info.orcaCommit?.take(shortHash)
    let engine = ["OrcaSlicer \(info.orcaRelease)", build.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ")
    let platform = "\(osType) \(device.androidRelease)"
    let phone = device.model
    let memory = ramInfo(device.memoryBytes) + " RAM"
    return SystemInformation(
        version: version,
        engine: info.orcaRelease,
        build: build,
        buildUrl: info.orcaCommit.map { orcaCommitUrl + $0 },
        lines: [platform, phone, device.packageType, memory],
        osType: osType,
        text: [
            ("Version", version),
            ("Engine", engine),
            ("Package", device.packageType),
            ("Platform", platform),
            ("Device", phone),
            ("Memory", memory),
        ].map { label, value in
            label + String(repeating: " ", count: max(labelWidth - label.utf16.count, 0)) + ":  " + value
        }.joined(separator: "\n")
    )
}

/// GetRAMinfo(): the memory in GB with one decimal.
func ramInfo(_ bytes: Int64) -> String {
    // roundToLong(): Math.round(), which rounds a half up.
    let gigabytes = Double(bytes) / 107374182.40
    let floor = gigabytes.rounded(.down)
    let tenths = Int64(gigabytes - floor >= 0.5 ? floor + 1 : floor)
    return "\(tenths / 10).\(tenths % 10) GB"
}

/// GetMONinfo(): each screen as "<width>x<height>-<scale>%", then the text scaling as Windows has it.
///
/// iOS: the system information leaves the screens out (systemInformationOf()).
func monitorsInfo(_ displays: [DisplayDetails], _ fontScale: Float) -> String {
    if displays.isEmpty { return unknown }
    let screens = displays.map { "\($0.width)x\($0.height)-\(formatFixed(Double($0.scale) * 100.0, 0))%" }.joined(separator: "  ")
    return screens + "  TextScaling-\(formatFixed(Double(fontScale) * 100.0, 0))%"
}

/// The encodeStr() of "Report issue": the unreserved characters as they are, every other byte of UTF-8 as %XX.
func urlEncode(_ text: String) -> String {
    var encoded = ""
    for byte in text.utf8 {
        let c = Int(byte)
        let char = Character(Unicode.Scalar(byte))
        if c < 0x80 && (char.isLetter || char.isNumber || "-_.~".contains(char)) {
            encoded.append(char)
        } else {
            encoded += String(format: "%%%02X", locale: Locale(identifier: "en_US_POSIX"), c)
        }
    }
    return encoded
}

private let shortHash = 7
private let labelWidth = 10
private let unknown = "Unknown"
