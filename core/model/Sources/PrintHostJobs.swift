// Port of :core:model PrintHostJobs.kt of the Android version.

/// PrintHostQueueDialog::JobState: where an upload of the queue is. Cancel
/// applies to the states before `error` (`state < ST_ERROR`).
public enum PrintHostJobState: Hashable, Sendable, CaseIterable {
    case queued
    case uploading
    case error
    case cancelled
    case completed

    /// PrintHostQueueDialog::on_list_select(): "Cancel selected" is enabled.
    public var cancellable: Bool { ordinal < PrintHostJobState.error.ordinal }
}

/// A row of PrintHostQueueDialog: an upload the user sent, which waits for the
/// ones before it, goes out, and ends completed, with an error or cancelled.
public struct PrintHostJob: Hashable, Sendable {
    /// The ID column: 1 for the first upload since the app started.
    public var id: Int
    /// printhost->get_host(): the Host column.
    public var host: String
    /// upload_path: the Filename column.
    public var uploadPath: String
    /// The Size column in bytes; -1 for "unknown".
    public var size: Int64
    public var state: PrintHostJobState
    /// The Progress column, 0 to 100.
    public var progress: Int
    /// COL_ERRORMSG: what on_error() shows, "Error uploading to print host:"
    /// and the host's message; empty unless the job ended with an error.
    public var error: [OrcaText]
    /// A page the host opens after the upload (SimplyPrint's import, 3DPrinterOS's quick print).
    public var openUrl: String?
    /// PrintHostJob::switch_to_device_tab: the Device tab shows once the upload went through.
    public var switchToDeviceTab: Bool
    /// Whether the screen has shown how the job ended.
    public var reported: Bool

    public init(
        id: Int,
        host: String,
        uploadPath: String,
        size: Int64,
        state: PrintHostJobState,
        progress: Int = 0,
        error: [OrcaText] = [],
        openUrl: String? = nil,
        switchToDeviceTab: Bool = false,
        reported: Bool = false
    ) {
        self.id = id
        self.host = host
        self.uploadPath = uploadPath
        self.size = size
        self.state = state
        self.progress = progress
        self.error = error
        self.openUrl = openUrl
        self.switchToDeviceTab = switchToDeviceTab
        self.reported = reported
    }
}
