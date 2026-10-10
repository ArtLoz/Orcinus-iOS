// Port of :feature:sidebar ProjectShortcuts.kt of the Android version.

import CoreModel
import CoreUI
import SwiftUI

/// MainFrame's wxEVT_CHAR_HOOK for the File menu: Ctrl+N, Ctrl+O, Ctrl+S,
/// Ctrl+Shift+S, Ctrl+I and Ctrl+G do what the sidebar's File menu and its
/// plate menu's Add Models do, each when its item is enabled (can_save(),
/// can_save_as(), can_open_project(), can_add_models(), can_export_gcode()).
/// It stands beside the sidebar, which a collapsed panel no longer shows, and
/// shares its view model.
///
/// iOS: a view that draws nothing, which the workspace places behind its
/// content, with the view model it keeps for PlateSidebar, as the activity's
/// ViewModelStore gives both the one createViewModel builds. Its pickers and
/// its dialog are presented from it.
public struct ProjectShortcuts: View {
    private let viewModel: SidebarViewModel
    @State private var nameError: String?
    /// The launch of a document launcher that waits for its picker (DocumentLaunchers.swift).
    @State private var documentLaunch: DocumentLaunch?
    @Environment(\.orcaCatalog) private var catalog

    public init(viewModel: SidebarViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Color.clear
            .nameErrorDialog(message: nameError, onDismiss: { nameError = nil })
            .shortcutHandler { action in
                // The state as the key comes, which the delegated state of the Android version reads.
                let state = viewModel.state
                switch action {
                case .newProject: if state.canStartProject { viewModel.newProject() }
                case .openProject: if state.canStartProject { openPicker.launch() }
                case .saveProject:
                    if state.canSaveProject && state.projectDirty {
                        if viewModel.projectNeedsDocument { projectPicker.launch(viewModel.projectFileName(untitled)) } else { viewModel.saveProject() }
                    }
                case .saveProjectAs: if state.canSaveProject { projectPicker.launch(viewModel.projectFileName(untitled)) }
                case .importModels: if state.canStartProject && state.canSaveProject { modelPicker.launch() }
                case .exportSlicedFile:
                    if state.canExportSliced {
                        if let error = viewModel.slicedNameError() {
                            nameError = error
                        } else {
                            slicedPicker.launch(viewModel.slicedName() ?? ((state.projectName ?? untitled) + ".gcode.3mf"))
                        }
                    }
                default: return false
                }
                return true
            }
            .documentLaunches($documentLaunch)
    }

    private var untitled: String { catalog.translate("Untitled") }

    private var openPicker: DocumentLauncher {
        DocumentLauncher(contract: .openDocument, launches: $documentLaunch) { uris in
            if let uri = uris.first { viewModel.openProject(uri) }
        }
    }

    private var modelPicker: DocumentLauncher {
        DocumentLauncher(contract: .openMultipleDocuments, launches: $documentLaunch) { uris in
            if !uris.isEmpty { viewModel.addModels(uris) }
        }
    }

    private var projectPicker: DocumentLauncher {
        DocumentLauncher(contract: .createDocument(mimeType: projectMimeType), launches: $documentLaunch) { uris in
            if let uri = uris.first { viewModel.saveProject(uri) }
        }
    }

    private var slicedPicker: DocumentLauncher {
        DocumentLauncher(contract: .createDocument(mimeType: projectMimeType), launches: $documentLaunch) { uris in
            if let uri = uris.first { viewModel.exportSliced(uri, false) }
        }
    }
}

/// The type of a 3MF project, and of a sliced file.
private let projectMimeType = "model/3mf"
