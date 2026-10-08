// Port of :feature:setup navigation/SetupNavigation.kt of the Android version.

import SwiftUI

/// OrcaSlicer's Setup Wizard, opened over the whole window at [start].
public struct SetupNavKey: Hashable, Codable, Sendable {
    public var start: SetupStart

    public init(start: SetupStart) {
        self.start = start
    }
}

/// Registers the Setup Wizard. [createViewModel] builds its view model from the
/// app's dependencies; [onClose] removes the wizard once it has done its work,
/// after [onCreatePrinter] when its "Create" asked for CreatePrinterPresetDialog
/// (Sidebar::create_printer_preset()).
///
/// iOS: Kotlin's setupEntry is the page of a SetupNavKey, which the app's
/// navigationDestination draws. The view model is made the first time the page
/// is drawn and goes with the page, as the entry's ViewModelStore keeps it.
/// `covered` is Kotlin's lambda read where the app draws the destination, which
/// it does again whenever its stack changes.
public struct SetupEntry: View {
    private let key: SetupNavKey
    private let createViewModel: (SetupStart) -> SetupWizardViewModel
    private let onClose: () -> Void
    private let onCreatePrinter: () -> Void
    /// Whether a page covers the wizard.
    private let covered: Bool
    /// EditFilamentPresetDialog's "Edit Preset": the filament tab of the preset over the wizard.
    private let onEditFilamentPreset: (_ filamentId: String, _ preset: String) -> Void
    @State private var store = EntryViewModel()

    public init(
        key: SetupNavKey,
        createViewModel: @escaping (SetupStart) -> SetupWizardViewModel,
        onClose: @escaping () -> Void,
        onCreatePrinter: @escaping () -> Void = {},
        covered: Bool = false,
        onEditFilamentPreset: @escaping (_ filamentId: String, _ preset: String) -> Void = { _, _ in }
    ) {
        self.key = key
        self.createViewModel = createViewModel
        self.onClose = onClose
        self.onCreatePrinter = onCreatePrinter
        self.covered = covered
        self.onEditFilamentPreset = onEditFilamentPreset
    }

    public var body: some View {
        SetupWizardRoute(
            viewModel: store.viewModel(key) { createViewModel(key.start) },
            onClose: onClose,
            onCreatePrinter: onCreatePrinter,
            covered: covered,
            onEditFilamentPreset: onEditFilamentPreset
        )
    }
}

/// viewModel { createViewModel(key.start) }: the view model of the entry, made
/// once for its key; a view's @State keeps it, and drops it with the page.
@MainActor
private final class EntryViewModel {
    private var key: SetupNavKey?
    private var made: SetupWizardViewModel?

    func viewModel(_ key: SetupNavKey, _ create: () -> SetupWizardViewModel) -> SetupWizardViewModel {
        if let made, self.key == key { return made }
        let viewModel = create()
        self.key = key
        made = viewModel
        return viewModel
    }
}
