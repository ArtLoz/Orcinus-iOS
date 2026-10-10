// Port of :feature:device DeviceViewModel.kt of the Android version.

import CoreConcurrency
import CoreModel
import Domain
import Foundation
import Observation

/// What the Device tab shows: the printer's host as its preset holds it, or why it cannot.
public struct DeviceUiState: Hashable, Sendable {
    public var connection: PrinterConnection?
    public var problem: String?

    public init(connection: PrinterConnection? = nil, problem: String? = nil) {
        self.connection = connection
        self.problem = problem
    }
}

/// MainFrame's Device tab for a printer that is not BambuLab's (PrinterWebView):
/// the page of the printer's host, which it loads again whenever the presets
/// change (Sidebar::update_all_preset_comboboxes() calls load_printer_url()),
/// and what Elegoo's page asks of the app (ElegooPrinterWebViewHandler).
@MainActor
@Observable
public final class DeviceViewModel {
    private let devicePage: DevicePageUseCase

    private let viewModelScope = AppScope()

    /// Kotlin's private `view`, which only the screen reads (`state = view.asStateFlow()`).
    public private(set) var state: DeviceUiState

    /// PrinterWebView::update_mode(): the page's developer tools follow the Preferences' Developer mode.
    public private(set) var developerMode: Bool

    public init(
        observePlate: ObservePlateUseCase,
        devicePage: DevicePageUseCase,
        preferences: AppPreferences
    ) {
        self.devicePage = devicePage
        state = DeviceUiState()
        // stateIn(viewModelScope, SharingStarted.Eagerly, false)
        developerMode = false
        viewModelScope.launch { @MainActor [weak self] in
            for await next in preferences.values.changes(of: { AppConfigKeys.bool(value: $0[AppConfigKeys.developerMode]) }) {
                self?.developerMode = next
            }
        }
        let plate = observePlate()
        viewModelScope.launch { @MainActor [weak self] in
            for await _ in plate.changes(of: { Pair($0.presets, $0.connectionSaves) }) {
                await self?.load()
            }
        }
    }

    deinit {
        viewModelScope.cancelAll()
    }

    /// The tab is shown again: its page follows the preset as it stands now.
    public func reload() {
        viewModelScope.launch { @MainActor [weak self] in await self?.load() }
    }

    /// handle_get_sn_request(): the printer's serial number, as far as the app knows it.
    public func serialNumber() async -> String { await devicePage.serialNumber() }

    /// handle_upload_request(): a file the page picked, stored on the printer.
    public func upload(_ path: String, _ onProgress: @escaping @Sendable (Float) -> Void) async -> PrintHostUploadOutcome {
        await devicePage.upload(path, onProgress)
    }

    private func load() async {
        let outcome = await devicePage()
        // Kotlin's suspension stops at a cancelled scope before the state is written.
        if Task.isCancelled { return }
        state = switch outcome {
        case .success(let success): DeviceUiState(connection: success.connection)
        case .failure(let failure): DeviceUiState(problem: failure.message)
        }
    }
}

/// Kotlin's Pair, which compares and hashes by value where a Swift tuple does not.
internal struct Pair<A, B> {
    var first: A
    var second: B

    init(_ first: A, _ second: B) {
        self.first = first
        self.second = second
    }
}

extension Pair: Equatable where A: Equatable, B: Equatable {}

extension Pair: Hashable where A: Hashable, B: Hashable {}

extension Pair: Sendable where A: Sendable, B: Sendable {}
