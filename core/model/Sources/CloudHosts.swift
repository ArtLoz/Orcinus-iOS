// Port of :core:model CloudHosts.kt of the Android version.

/// What a login outside the app came to (OAuthDialog, 3DPrinterOS's
/// TokenAuthDialog): the host keeps the login, or says why there is none.
public enum CloudLoginOutcome: Hashable, Sendable {
    case success
    case failure(Failure)

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// A project of the 3DPrinterOS cloud, which a project file goes into.
public struct CloudProject: Hashable, Sendable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// A printer type of the 3DPrinterOS cloud, which the uploaded file is set to.
public struct CloudPrinterType: Hashable, Sendable {
    public var id: String
    public var description: String

    public init(id: String, description: String) {
        self.id = id
        self.description = description
    }
}

/// 3DPrinterOS's session check and the lists UploadOptionsDialog offers.
public enum Printer3dOsListsOutcome: Hashable, Sendable {
    case success(Success)
    case failure(Failure)

    public struct Success: Hashable, Sendable {
        public var projects: [CloudProject]
        public var printerTypes: [CloudPrinterType]

        public init(projects: [CloudProject], printerTypes: [CloudPrinterType]) {
            self.projects = projects
            self.printerTypes = printerTypes
        }

        /// UploadOptionsDialog's printer type at first: the only one, or with
        /// several the first naming the printer's model (Find(), which an empty
        /// model always matches) — with several, it asks to check it
        /// (`asksForPrinterType`) even then.
        public func initialPrinterType(printerModel: String) -> Int? {
            // Kotlin's contains() finds an empty string; Foundation's contains() does not.
            printerTypes.count == 1 ? 0 : printerTypes.firstIndex { printerModel.isEmpty || $0.description.contains(printerModel) }
        }

        /// "Printer type not found, please select manually.", shown whenever there is more than one.
        public var asksForPrinterType: Bool { printerTypes.count > 1 }

        /// upload(): the project typed or picked is found by its name, or made
        /// with it; the printer type by its description.
        public func choice(project: String, printerType: CloudPrinterType) -> Printer3dOsChoice {
            Printer3dOsChoice(
                projectId: project.isEmpty ? "" : projects.first(where: { $0.name == project })?.id ?? "",
                projectName: project,
                printerTypeId: printerTypes.first(where: { $0.description == printerType.description })?.id ?? ""
            )
        }
    }

    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// UploadOptionsDialog's choice: a single file (no project), a project of the
/// cloud (`projectId`) or else a new one of `projectName`, and the printer type.
public struct Printer3dOsChoice: Hashable, Sendable {
    public var projectId: String
    public var projectName: String
    public var printerTypeId: String

    public init(projectId: String = "", projectName: String = "", printerTypeId: String) {
        self.projectId = projectId
        self.projectName = projectName
        self.printerTypeId = printerTypeId
    }
}

/// What OrcaSlicer's Obico host and PhysicalPrinterDialog build from the address of an Obico server.
public enum ObicoHost {
    /// Obico::make_url(): a path of the server, http:// in front of an address without a scheme.
    public static func url(host: String, path: String) -> String {
        if host.hasPrefix("http://") || host.hasPrefix("https://") {
            host.hasSuffix("/") ? host + path : "\(host)/\(path)"
        } else {
            "http://\(host)/\(path)"
        }
    }

    /// Obico::get_login_url(): the page PrinterCloudAuthDialog logs in on, which hands back the token.
    public static func loginUrl(host: String) -> String {
        url(host: host, path: "o/authorize?response_type=token&client_id=OrcaSlicer&hide_navbar=true")
    }

    /// PhysicalPrinterDialog::update_ports(): the control page of the printer
    /// chosen ("Name [id]"), which becomes the Device tab's page; empty without
    /// a server, a printer or its id.
    public static func webUi(host: String, port: String) -> String {
        if host.isEmpty || port.isEmpty { return "" }
        // asciiOnlyDigits(): \d of Kotlin's (Java's) Regex is [0-9].
        guard let id = port.firstMatch(of: #/\[(\d+)]/#.asciiOnlyDigits())?.1 else { return "" }
        return "\(host)/printers/\(id)/control"
    }
}
