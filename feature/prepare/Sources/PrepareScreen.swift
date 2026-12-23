// Port of :feature:prepare PrepareScreen.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import Foundation
import RenderScene
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct PrepareRoute: View {
    private let viewModel: PrepareViewModel
    /// How many times the workspace switched to the page (EVT_GLVIEWTOOLBAR_3D), which then shows the 3D view.
    private let shown: Int
    private let onSliceRequested: () -> Void
    private let onOpenSidebar: () -> Void
    /// A setting a validation notification jumps to opens on its tab's page.
    private let onOpenSetting: (SearchOption) -> Void
    /// The object menus' "Edit in Parameter Table" (Plater::PopupObjectTableBySelection).
    private let onOpenObjectTable: (SettingsItem?) -> Void
    /// The assembly view shows in the 3D view's place, or no longer, which the Calibration menu goes by.
    private let onAssemblyViewChange: (Bool) -> Void
    /// iOS: the page is the workspace's tab shown; the workspace keeps it under its other tabs.
    private let visible: Bool
    // select_view_3D("3D") once the workspace switched to the page; a page made anew,
    // or turned with the phone, has seen the switches before it.
    @State private var seenShown: Int
    // "Export as one STL/DRC" and "Replace 3D file": the object waits for the
    // document the user picks, as the desktop app waits for its file dialog.
    @State private var exportTarget: String?
    @State private var exportFormat = MeshFormat.stl
    // The multi-selection menu's export: one file, or the folder of a file each.
    @State private var selectionExportFormat = MeshFormat.stl
    // The plate menu's "Replace all with 3D files": the plate whose objects the folder's files replace.
    @State private var replaceAllPlate: Int?
    @State private var replaceAllTarget: String?
    @State private var replaceAllInstance = 0
    // ObjectList::load_subobject()'s file dialog (GUI_App::import_model), which takes several files at once.
    // iOS: the type itself, which Kotlin keeps by its name for rememberSaveable.
    @State private var loadTarget: (mesh: String, type: VolumeType)?
    @State private var replaceTarget: String?
    @State private var replaceInstance = 0
    // The volume the file replaces: the object's own mesh, or the part menu's volume.
    @State private var replaceVolume = 0
    // iOS: the launchers (rememberLauncherForActivityResult) are the page's one
    // fileImporter and one fileExporter, which open while `picking` and
    // `creating`; `picker` and `creator` are the launcher launched last, whose
    // result they take.
    @State private var picker = DocumentLauncher.modelPicker
    @State private var picking = false
    @State private var creator = DocumentCreator.meshExport("")
    @State private var creating = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaWindowLayout) private var layout
    /// currentOrcaWindowTall()
    @Environment(\.orcaWindowTall) private var tall
    @Environment(\.documentReference) private var documentReference

    init(
        viewModel: PrepareViewModel,
        shown: Int = 0,
        onSliceRequested: @escaping () -> Void,
        onOpenSidebar: @escaping () -> Void = {},
        onOpenSetting: @escaping (SearchOption) -> Void = { _ in },
        onOpenObjectTable: @escaping (SettingsItem?) -> Void = { _ in },
        onAssemblyViewChange: @escaping (Bool) -> Void = { _ in },
        visible: Bool = true
    ) {
        self.viewModel = viewModel
        self.shown = shown
        self.onSliceRequested = onSliceRequested
        self.onOpenSidebar = onOpenSidebar
        self.onOpenSetting = onOpenSetting
        self.onOpenObjectTable = onOpenObjectTable
        self.onAssemblyViewChange = onAssemblyViewChange
        self.visible = visible
        _seenShown = State(initialValue: shown)
    }

    var body: some View {
        let state = viewModel.state
        let assemblyShown = state.assemblyView != nil
        let canvas = viewModel.canvas
        let textFamilies = viewModel.textFamilies
        let untitledName = catalog.translate("Untitled")
        PrepareScreen(
            state: state,
            layout: layout,
            // The file dialog of the desktop app takes several files at once.
            onAddModel: { launch(.modelPicker) },
            onAddCalibrationCube: { viewModel.addCalibrationCube() },
            onSelectObject: { viewModel.selectObject($0) },
            onMoveWipeTower: { viewModel.moveWipeTower($0, $1) },
            onTogglePainting: { viewModel.togglePainting($0) },
            paintingActions: paintingActions,
            onPlaceObject: { viewModel.placeObject($0, $1, $2) },
            onPlaceObjects: { viewModel.placeObjects($0, $1) },
            onSetAutoDrop: { viewModel.setAutoDrop($0, $1) },
            onDeleteObject: { viewModel.deleteObject($0) },
            objectMenuActions: objectMenuActions(untitledName),
            onPaste: { viewModel.paste() },
            onToggleGizmo: { viewModel.toggleGizmo($0) },
            onCloseGizmo: { viewModel.closeGizmo() },
            onSetPosition: { viewModel.setPosition($0, $1) },
            onAutoOrient: { viewModel.autoOrient() },
            onAddInstance: { viewModel.addInstance() },
            onRemoveInstance: { viewModel.removeInstance() },
            arrangeActions: ArrangeActions(
                toggle: { viewModel.toggleArrangeOptions() },
                change: { viewModel.changeArrangeSettings($0) },
                reset: { viewModel.resetArrangeSettings() },
                arrange: { viewModel.arrange() },
                clearCalibrationRegion: { viewModel.clearCalibrationRegion() }
            ),
            rotationActions: RotationActions(
                rotateBy: { viewModel.rotateBy($0, $1) },
                setRotation: { viewModel.setRotation($0, $1) },
                reset: { viewModel.resetRotation() },
                resetToZero: { viewModel.resetRotationToZero() }
            ),
            scaleActions: ScaleActions(
                setScale: { viewModel.setScale($0, $1) },
                setSize: { viewModel.setSize($0, $1) },
                setUniform: { viewModel.setUniformScale($0) },
                reset: { viewModel.resetScale() },
                setCoordinates: { viewModel.setScaleCoordinates($0) },
                setObjectCoordinates: { viewModel.setMoveObjectCoordinates($0) }
            ),
            onSlice: {
                onSliceRequested()
                viewModel.slice()
            },
            onCancelSlicing: { viewModel.cancelSlicing() },
            onDismissProblem: { viewModel.dismissProblem() },
            notificationActions: notificationActions,
            onRepairObject: { viewModel.repairSelected() },
            onJumpTo: { viewModel.jumpTo($0) },
            onSliceModeChange: { viewModel.chooseSliceMode($0) },
            onUndo: { viewModel.undo() },
            onRedo: { viewModel.redo() },
            plateMenuActions: plateMenuActions,
            simplifyActions: simplifyActions,
            plateActions: plateActions,
            cutActions: cutActions,
            layerActions: layerActions,
            textActions: textActions,
            textFamilies: textFamilies,
            svgActions: svgActions,
            measureActions: measureActions,
            brimEarsActions: brimEarsActions,
            textureActions: textureActions,
            meshBooleanActions: meshBooleanActions,
            assemblyActions: AssemblyActions(
                toggle: { viewModel.toggleAssembly() },
                setMode: { viewModel.setAssemblyMode($0) },
                assemble: { viewModel.assemble($0, $1) },
                flip: { viewModel.flipByFace2() }
            ),
            assemblyViewActions: assemblyViewActions,
            canvas: canvas,
            onSetCanvas: { viewModel.setCanvasOption($0, $1) },
            sectionActions: SectionViewActions(
                setRatio: { viewModel.setSectionRatio($0) },
                toggle: { viewModel.toggleSection() },
                alignToCamera: { viewModel.alignSectionToCamera() }
            ),
            onSectionAim: { viewModel.sectionAimed($0) },
            onToggleXray: { viewModel.toggleXray() },
            onSetMoveObjectCoordinates: { viewModel.setMoveObjectCoordinates($0) },
            onTranslateInObject: { viewModel.translateInObject($0, $1) },
            onPlaceVolume: { viewModel.placeVolume($0, $1, $2) },
            onGroupSphere: { viewModel.setGroupSphere($0) },
            onToggleSelected: { viewModel.toggleSelected($0) },
            onAddToSelection: { viewModel.addToSelection($0) },
            onDoubleTap: { viewModel.switchSettingsScope() },
            onDropFiles: { viewModel.dropFiles($0, $1, $2, $3) },
            tall: tall,
            visible: visible
        )
        // LaunchedEffect(viewModel) { viewModel.settingToOpen.collect(onOpenSetting) }
        .task(id: ObjectIdentifier(viewModel)) {
            for await option in viewModel.settingToOpen {
                onOpenSetting(option)
            }
        }
        // LaunchedEffect(assemblyShown)
        .onChange(of: assemblyShown, initial: true) { onAssemblyViewChange(assemblyShown) }
        // LaunchedEffect(shown)
        .onChange(of: shown, initial: true) {
            if shown != seenShown {
                seenShown = shown
                viewModel.returnFromAssemblyView()
            }
        }
        // The default styles of the text tool are named in the app's language (_u8L()):
        // SideEffect, once for each catalogue.
        .onChange(of: ObjectIdentifier(catalog), initial: true) {
            viewModel.styleNames = { [catalog] name in catalog.translate(name) }
        }
        .fileImporter(
            isPresented: $picking,
            allowedContentTypes: picker.contentTypes,
            allowsMultipleSelection: picker.multiple,
            onCompletion: { result in picked((try? result.get()) ?? []) },
            onCancellation: { picked([]) }
        )
        .fileExporter(
            isPresented: $creating,
            document: PlaceholderDocument(),
            contentTypes: [creator.contentType],
            defaultFilename: creator.name,
            onCompletion: { result in created(try? result.get()) },
            onCancellation: { created(nil) }
        )
    }

    /// launch() of a launcher: its picker opens.
    private func launch(_ launcher: DocumentLauncher) {
        picker = launcher
        picking = true
    }

    /// launch(name) of a CreateDocument launcher: iOS's exporter opens with the name.
    private func launch(_ launcher: DocumentCreator) {
        creator = launcher
        creating = true
    }

    /// What the launchers do with the documents picked; none for a pick cancelled, as their null URIs.
    private func picked(_ urls: [URL]) {
        let uris = urls.map { documentReference($0).value }
        let uri = uris.first
        switch picker {
        case .modelPicker:
            if !uris.isEmpty { viewModel.addModels(uris) }
        // GUI_App::import_zip(): "Choose ZIP file", of the ZIP files alone.
        case .zipPicker:
            if let uri { viewModel.importZip(uri) }
        case .selectionExportFolder:
            if let uri { viewModel.exportSelection(selectionExportFormat, true, uri) }
        case .selectionReplacementFolder:
            if let uri { viewModel.replaceAllInSelection(uri) }
        case .plateReplacementFolder:
            let plate = replaceAllPlate
            replaceAllPlate = nil
            if let uri, let plate { viewModel.replaceAllOnPlate(plate, uri) }
        case .replacementFolder:
            let mesh = replaceAllTarget
            replaceAllTarget = nil
            if let uri, let mesh { viewModel.replaceAllVolumes(PlateInstanceId(mesh: ScenePath(mesh), instance: replaceAllInstance), uri) }
        case .volumePicker:
            let target = loadTarget
            loadTarget = nil
            if !uris.isEmpty, let target {
                viewModel.loadVolumes(ScenePath(target.mesh), target.type, uris)
            }
        case .replacement:
            let mesh = replaceTarget
            replaceTarget = nil
            if let uri, let mesh { viewModel.replaceMesh(PlateInstanceId(mesh: ScenePath(mesh), instance: replaceInstance), replaceVolume, uri) }
        // choose_svg_file() and "Save as" of the SVG tool.
        case .svgPicker:
            viewModel.svgPicked(uri)
        }
    }

    /// What the CreateDocument launchers do with the document made; none for an export cancelled.
    private func created(_ url: URL?) {
        let uri = url.map { documentReference($0).value }
        switch creator {
        case .meshExport:
            let mesh = exportTarget
            exportTarget = nil
            if let uri, let mesh { viewModel.exportMesh(ScenePath(mesh), exportFormat, uri) }
        case .selectionExport:
            if let uri { viewModel.exportSelection(selectionExportFormat, false, uri) }
        case .svgSaver:
            if let uri { viewModel.saveSvgAs(uri) }
        }
    }

    private var paintingActions: PaintingActions {
        PaintingActions(
            paint: { viewModel.paint($0, $1) },
            setState: { viewModel.paintWith($0) },
            setRadius: { viewModel.setBrushRadius($0) },
            setTool: { viewModel.setPaintTool($0) },
            setFillAngle: { viewModel.setFillAngle($0) },
            setHighlightAngle: { viewModel.setHighlightAngle($0) },
            setOverhangsOnly: { viewModel.setOverhangsOnly($0) },
            setVerticalOnly: { viewModel.setVerticalOnly($0) },
            setGapArea: { viewModel.setGapArea($0) },
            fillGaps: { viewModel.fillGaps() },
            enableFuzzySkin: { viewModel.enablePaintedFuzzySkin() },
            clear: { viewModel.clearPainting() },
            close: { viewModel.closePainting() },
            sectionPlane: { viewModel.setPaintingSectionPlane($0, $1) },
            setHorizontalOnly: { viewModel.setHorizontalOnly($0) },
            setEdgeDetection: { viewModel.setEdgeDetection($0) },
            setCursorHeight: { viewModel.setCursorHeight($0) },
            setRemap: { viewModel.setRemap($0, $1) },
            resetRemap: { viewModel.resetRemap() },
            remap: { viewModel.remapFilaments() }
        )
    }

    private func objectMenuActions(_ untitledName: String) -> PrepareObjectMenuActions {
        PrepareObjectMenuActions(
            addInstance: { viewModel.addInstanceOf($0) },
            removeInstance: { viewModel.removeInstanceOf($0) },
            setNumberOfInstances: { viewModel.setInstancesOf($0, $1) },
            manipulate: { viewModel.manipulate($0, $1) },
            addPart: { viewModel.addPartTo($0, $1, $2, $3) },
            addHeightRange: { viewModel.addHeightRangeTo($0) },
            edit: { viewModel.editObjectAt($0, $1) },
            fillBed: { viewModel.fillBedWith($0) },
            setAsIndividual: { viewModel.setAsIndividualObject($0) },
            clone: { viewModel.clone($0, $1, $2) },
            cut: { viewModel.cutObjectAt($0) },
            copy: { viewModel.copyObjectAt($0) },
            paste: { viewModel.pasteInto($0) },
            simplify: { viewModel.simplifyAt($0) },
            setPrintable: { viewModel.setPrintableAt($0, $1) },
            setFilament: { viewModel.setFilamentAt($0, $1) },
            toggleFlushOption: { viewModel.toggleFlushOptionAt($0, $1) },
            editProcessSettings: { index in
                viewModel.editProcessSettingsAt(index)
                onOpenSidebar()
            },
            copyProcessSettings: { viewModel.copyProcessSettingsAt($0) },
            pasteProcessSettings: { viewModel.pasteProcessSettingsAt($0) },
            replace: { index in
                if let copy = viewModel.copyOf(index), viewModel.toolsClosedForReplace() {
                    replaceTarget = copy.mesh.value
                    replaceInstance = copy.instance
                    replaceVolume = 0
                    launch(.replacement)
                }
            },
            replaceAll: { index in
                if let copy = viewModel.copyOf(index), viewModel.toolsClosedForReplace() {
                    replaceAllTarget = copy.mesh.value
                    replaceAllInstance = copy.instance
                    launch(.replacementFolder)
                }
            },
            export: { index, format, name in
                if let copy = viewModel.copyOf(index) {
                    exportTarget = copy.mesh.value
                    exportFormat = format
                    launch(.meshExport(exportFileName(name, format)))
                }
            },
            invalidateCutInfo: { viewModel.invalidateCutInfoAt($0) },
            loadPart: { index, type in
                if let copy = viewModel.copyOf(index) {
                    loadTarget = (mesh: copy.mesh.value, type: type)
                    launch(.volumePicker)
                }
            },
            reloadFromDisk: { viewModel.reloadFromDiskAt($0) },
            selection: SelectionMenuActions(
                cut: { viewModel.cutSelection() },
                copy: { viewModel.copySelection() },
                paste: { viewModel.pasteIntoSelection() },
                edit: { viewModel.editSelection($0) },
                center: { viewModel.centerSelection() },
                drop: { viewModel.dropSelection() },
                delete: { viewModel.deleteSelection() },
                setPrintable: { viewModel.setSelectionPrintable($0) },
                setAutoDrop: { viewModel.setSelectionAutoDrop($0) },
                editProcessSettings: {
                    viewModel.editSelectionProcessSettings()
                    onOpenSidebar()
                },
                pasteProcessSettings: { viewModel.pasteSelectionProcessSettings() },
                setFilament: { viewModel.setSelectionFilament($0) },
                replaceAll: { if viewModel.toolsClosedForReplace() { launch(.selectionReplacementFolder) } },
                export: { format, multi in
                    selectionExportFormat = format
                    if multi {
                        launch(.selectionExportFolder)
                    } else {
                        launch(.selectionExport(viewModel.selectionExportName(format, untitledName)))
                    }
                }
            ),
            part: PreparePartMenuActions(
                rename: { viewModel.renameVolume($0, $1) },
                copy: { viewModel.copyVolumeAt($0, $1, $2) },
                delete: { viewModel.removeVolume($0) },
                edit: { viewModel.editVolume($0, $1) },
                simplify: { viewModel.simplifyVolumeAt($0, $1) },
                center: { viewModel.centerVolumeAt($0, $1) },
                drop: { viewModel.dropVolumeAt($0, $1) },
                mirror: { viewModel.mirrorVolumeAt($0, $1, $2) },
                editProcessSettings: { index, volume in
                    viewModel.editVolumeProcessSettingsAt(index, volume)
                    onOpenSidebar()
                },
                copyProcessSettings: { viewModel.copyVolumeProcessSettings($0) },
                pasteProcessSettings: { viewModel.pasteVolumeProcessSettings($0) },
                changeType: { viewModel.setVolumeType($0, $1) },
                setPreciseSeamType: { viewModel.setPreciseSeamType($0, $1) },
                reloadFromDisk: { viewModel.reloadVolumeFromDisk($0) },
                replace: { index, volume in
                    if let copy = viewModel.copyOf(index), viewModel.toolsClosedForReplace() {
                        replaceTarget = copy.mesh.value
                        replaceInstance = copy.instance
                        replaceVolume = volume
                        launch(.replacement)
                    }
                },
                setFilament: { viewModel.setVolumeFilament($0, $1) }
            ),
            volumes: { index in
                VolumesMenuActions(
                    center: { viewModel.centerVolumesAt(index) },
                    drop: { viewModel.dropVolumesAt(index) },
                    delete: { viewModel.removeSelectedVolumes() },
                    edit: { viewModel.editSelectedVolumes($0) },
                    replaceAll: { if viewModel.toolsClosedForReplace() { launch(.selectionReplacementFolder) } },
                    editProcessSettings: {
                        viewModel.editSelectedVolumesProcessSettings()
                        onOpenSidebar()
                    },
                    pasteProcessSettings: { viewModel.pasteSelectedProcessSettings() },
                    changeType: { viewModel.setSelectedVolumesType($0) },
                    setPreciseSeamType: { viewModel.setSelectedPreciseSeamType($0) },
                    setFilament: { viewModel.setSelectedFilament($0) }
                )
            },
            openParameterTable: onOpenObjectTable
        )
    }

    private var plateMenuActions: PlateMenuActions {
        PlateMenuActions(
            addPrimitive: { viewModel.addPrimitiveShape($0, $1) },
            addHandyModel: { viewModel.addHandyModel($0) },
            showLabels: { viewModel.setCanvasOption(AppConfigKeys.showLabels, String($0)) },
            deleteAll: { viewModel.deleteAllObjects() },
            duplicatePlate: { viewModel.duplicatePlate() },
            importZip: { launch(.zipPicker) },
            selectPlateObjects: { viewModel.selectPlateObjects() },
            selectAllPlates: { viewModel.selectAllPlates() },
            deletePlateObjects: { viewModel.deletePlateObjects() },
            reloadAll: { viewModel.reloadAll() },
            replaceAllOnPlate: { index in
                if viewModel.toolsClosedForReplace() {
                    replaceAllPlate = index
                    launch(.plateReplacementFolder)
                }
            }
        )
    }

    private var plateActions: PlateActions {
        PlateActions(
            select: { viewModel.selectPlate($0) },
            add: { viewModel.addPlate() },
            delete: { viewModel.deletePlate($0) },
            lock: { viewModel.lockPlate($0) },
            rename: { viewModel.renamePlate($0, $1) },
            moveToFront: { viewModel.movePlateToFront($0) },
            orient: { viewModel.orientPlate($0) },
            arrange: { viewModel.arrangePlate($0) },
            settings: { viewModel.setPlateSettings($0, $1) },
            cancelSettings: { viewModel.cancelPlateSettings() },
            imexMode: { viewModel.setPlateImexMode($0) },
            cycleImexMode: { viewModel.cycleImexMode($0) },
            imexHeadFilament: { viewModel.setImexHeadFilament($0, $1) }
        )
    }

    private var notificationActions: NotificationActions {
        NotificationActions(
            closeSeqPrintInfo: { viewModel.dismissSeqPrintInfo() },
            closeExportFinished: { viewModel.dismissExportFinished() },
            closeNotice: { viewModel.dismissNoticeNotification($0) },
            simplify: { viewModel.simplifySuggested($0) },
            closeSimplifySuggestion: { viewModel.dismissSimplifySuggestion($0) },
            profileUpdates: { viewModel.closeProfileUpdates($0) },
            closeProfileUpdateInstalled: { viewModel.dismissProfileUpdateInstalled($0) },
            jumpToObjects: { viewModel.jumpToObjects($0) },
            cancelPlateJob: { viewModel.cancelPlateJob() },
            closeArrangeOngoing: { viewModel.dismissArrangeOngoing($0) },
            closeZeroSizeObject: { viewModel.dismissZeroSizeObject($0) }
        )
    }

    private var cutActions: CutActions {
        CutActions(
            toggle: { viewModel.toggleCut() },
            setPlane: { viewModel.setCutPlane($0, $1) },
            flip: { viewModel.flipCutPlane() },
            setPosition: { viewModel.setCutPosition($0) },
            resetPlane: { viewModel.resetCutPlane() },
            setKeep: { viewModel.setCutKeep($0, $1) },
            setPlaceOnCut: { viewModel.setCutPlaceOnCut($0, $1) },
            setFlip: { viewModel.setCutFlip($0, $1) },
            setCutToParts: { viewModel.setCutToParts($0) },
            perform: { viewModel.performCut($0) },
            cancel: { viewModel.closeCut() },
            connectors: CutConnectorActions(
                edit: { viewModel.editCutConnectors() },
                confirm: { viewModel.confirmCutConnectors() },
                cancel: { viewModel.cancelCutConnectors() },
                removeAll: { viewModel.removeCutConnectors() },
                flipPlane: { viewModel.flipCutPlaneForConnectors() },
                event: { viewModel.cutConnectorEvent($0) },
                selectAll: { viewModel.selectAllCutConnectors() },
                deleteSelected: { viewModel.deleteCutConnectors() },
                setSettings: { viewModel.setCutConnectorSettings($0) },
                setSnap: { viewModel.setCutSnap($0, $1) },
                settingsDone: { viewModel.finishCutConnectorEdit() },
                setAngle: { viewModel.setCutConnectorAngle($0) },
                resetAngle: { viewModel.resetCutConnectorAngle() }
            ),
            setKind: { viewModel.setCutKind($0) },
            setGroove: { viewModel.setCutGroove($0, $1) },
            resetGroove: { viewModel.resetCutGroove($0) },
            pixelSize: { viewModel.setViewPixel($0) },
            selectPart: { viewModel.selectCutPart($0, $1) },
            drawLine: { viewModel.setCutLineDrawing($0) },
            line: { viewModel.cutLineEvent($0) },
            reset: { viewModel.resetCut() },
            shift: { viewModel.shiftCutPlane($0) }
        )
    }

    private var textActions: TextActions {
        TextActions(
            toggle: { viewModel.toggleText($0, $1, $2) },
            add: { viewModel.addText($0, $1, $2, $3, $4) },
            addRequested: { viewModel.addRequestedText($0, $1, $2, $3) },
            edit: { viewModel.editText($0) },
            close: { viewModel.closeText() },
            setText: { viewModel.setText($0) },
            setStyle: { viewModel.setTextStyle($0) },
            setFont: { viewModel.setTextFont($0) },
            toggleItalic: { viewModel.toggleTextItalic() },
            toggleBold: { viewModel.toggleTextBold() },
            selectStyle: { viewModel.selectTextStyle($0) },
            reset: { viewModel.resetTextStyle() },
            setAdvanced: { viewModel.setTextAdvanced($0) },
            setType: { viewModel.setTextType($0) },
            saveStyle: { viewModel.saveTextStyle() },
            addStyle: { viewModel.addTextStyle($0) },
            renameStyle: { viewModel.renameTextStyle($0) },
            askDeleteStyle: { viewModel.askDeleteTextStyle() },
            deleteStyle: { viewModel.deleteTextStyle($0) },
            swapStyles: { viewModel.swapTextStyles($0, $1) },
            dismissNotice: { viewModel.dismissTextNotice() },
            moveText: { viewModel.moveText($0) },
            rotateText: { viewModel.rotateText($0) },
            setKeepUp: { viewModel.setTextKeepUp($0) },
            faceCamera: { viewModel.faceTextToCamera($0) },
            setCollection: { viewModel.setTextCollection($0) },
            drag: { viewModel.dragText($0) },
            turn: { viewModel.turnText($0) },
            openByDoubleTap: { viewModel.doubleTapVolume($0, $1) }
        )
    }

    private var svgActions: SvgActions {
        SvgActions(
            choose: { viewModel.chooseSvg($0, $1, $2, $3) },
            chooseRequested: { viewModel.chooseRequestedSvg($0, $1, $2) },
            pickFile: { launch(.svgPicker) },
            changeFile: {
                viewModel.chooseSvgFile()
                launch(.svgPicker)
            },
            edit: { viewModel.editSvg($0) },
            close: { viewModel.closeSvg() },
            setDepth: { viewModel.setSvgDepth($0) },
            setUseSurface: { viewModel.setSvgUseSurface($0) },
            setSize: { viewModel.setSvgSize($0, $1) },
            resetSize: { viewModel.resetSvgSize() },
            setKeepRatio: { viewModel.setSvgKeepRatio($0) },
            move: { viewModel.moveSvg($0) },
            rotate: { viewModel.rotateSvg($0) },
            setKeepUp: { viewModel.setSvgKeepUp($0) },
            mirror: { viewModel.mirrorSvg($0) },
            faceCamera: { viewModel.faceSvgToCamera($0) },
            setType: { viewModel.setSvgType($0) },
            reload: { viewModel.reloadSvg() },
            forgetPath: { viewModel.forgetSvgPath() },
            bake: { viewModel.bakeSvg() },
            saveAs: { if let name = viewModel.svgSaveName() { launch(.svgSaver(name)) } },
            drag: { viewModel.dragSvg($0) },
            turn: { viewModel.turnSvg($0) }
        )
    }

    private var measureActions: MeasureActions {
        MeasureActions(
            toggle: { viewModel.toggleMeasure() },
            close: { viewModel.closeMeasure() },
            touch: { viewModel.measureTouch($0) },
            reset: { viewModel.resetMeasure($0) },
            escape: { viewModel.escapeMeasure() },
            setPointSelection: { viewModel.setMeasurePointSelection($0) },
            editDistance: { viewModel.editMeasureDistance($0) },
            scale: { viewModel.scaleMeasure($0, $1) },
            cancelScale: { viewModel.cancelMeasureScale() }
        )
    }

    private var assemblyViewActions: AssemblyViewActions {
        AssemblyViewActions(
            open: { viewModel.openAssemblyView() },
            back: { viewModel.returnFromAssemblyView() },
            setExplosionRatio: { viewModel.setExplosionRatio($0) },
            setVisible: { viewModel.setAssemblyVisible($0) },
            fillColor: { viewModel.fillColor($0) },
            place: { viewModel.placeObjectInAssembly($0, $1, $2) },
            sectionPlane: { viewModel.setSectionPlane($0, $1) },
            setPartSelection: { viewModel.setAssemblyPartSelection($0) },
            selectVolume: { viewModel.selectAssemblyVolume($0, $1) }
        )
    }

    private var meshBooleanActions: MeshBooleanActions {
        MeshBooleanActions(
            toggle: { viewModel.toggleMeshBoolean() },
            close: { viewModel.closeMeshBoolean() },
            pick: { viewModel.pickMeshBooleanVolume($0) },
            setOperation: { viewModel.setMeshBooleanOperation($0) },
            selectTool: { viewModel.selectMeshBooleanTool($0) },
            clear: { viewModel.clearMeshBooleanVolume($0) },
            setDeleteInput: { viewModel.setMeshBooleanDeleteInput($0) },
            apply: { viewModel.applyMeshBoolean() }
        )
    }

    private var brimEarsActions: BrimEarsActions {
        BrimEarsActions(
            toggle: { viewModel.toggleBrimEars() },
            close: { viewModel.closeBrimEars() },
            touch: { viewModel.brimEarsTouch($0) },
            setRadius: { viewModel.setBrimEarRadius($0) },
            typeRadius: { viewModel.typeBrimEarRadius($0) },
            setMaxAngle: { viewModel.setBrimEarMaxAngle($0) },
            setDetectionRadius: { viewModel.setBrimEarDetectionRadius($0) },
            generate: { viewModel.generateBrimEars() },
            removeSelected: { viewModel.removeSelectedBrimEars() },
            removeAll: { viewModel.removeAllBrimEars() },
            setPainted: { viewModel.setPaintedBrim() }
        )
    }

    /// The texture tool's actions; the UV editor's thumbnail picks a texture for the active layer.
    private var textureActions: TextureActions {
        TextureActions(
            pick: { viewModel.pickTexture($0) },
            choose: { viewModel.textureChosen($0) },
            import: { viewModel.importTexture($0) },
            removeUserTexture: { viewModel.removeUserTexture($0) },
            select: { viewModel.selectTextureLayer($0) },
            remove: { viewModel.removeTextureLayer($0) },
            move: { viewModel.moveTextureLayer($0, $1) },
            setLayer: { viewModel.setTextureLayer($0, $1) },
            commitLayer: { viewModel.commitTextureLayer($0) },
            setQuality: { viewModel.setTextureQuality($0, $1, $2) },
            commitQuality: { viewModel.commitTextureQuality() },
            togglePreview: { viewModel.toggleTexturePreview() },
            bake: { viewModel.bakeTexture() },
            stop: { viewModel.stopTexture() },
            setPro: { viewModel.setTexturePro($0) },
            selectWholeModel: { viewModel.selectWholeTextureModel() },
            setOptions: { viewModel.setTextureOptions($0, $1) },
            commitOptions: { viewModel.commitTextureOptions() },
            setMesh: { viewModel.setTextureMesh($0, $1) },
            commitMesh: { viewModel.commitTextureMesh() },
            toggleSubdivision: { viewModel.toggleSubdivisionPreview() },
            subdivide: { viewModel.subdivideTexture() },
            remesh: { viewModel.remeshTexture() },
            smooth: { viewModel.smoothTextureMesh() },
            setMapping: { viewModel.setTextureMapping($0, $1) },
            captureView: { viewModel.captureTextureView($0) },
            setProjectOnlyVisible: { viewModel.setTextureProjectOnlyVisible($0, $1) },
            toggleFrame: { viewModel.toggleTextureFrame() },
            setFrame: { viewModel.setTextureFrame($0) },
            applyFrame: { viewModel.applyTextureFrame($0) },
            clearFrame: { viewModel.clearTextureFrame() },
            openAdjust: { viewModel.openTextureAdjust($0) },
            setAdjust: { viewModel.setTextureAdjust($0, $1) },
            commitAdjust: { viewModel.commitTextureAdjust() },
            closeAdjust: { viewModel.closeTextureAdjust() },
            saveAdjust: { viewModel.saveTextureAdjust() },
            moveTo: { viewModel.moveTextureLayerTo($0, $1) },
            setAutoUpdate: { viewModel.setTextureAutoUpdate($0) },
            toggleWireframe: { viewModel.toggleTextureWireframe() },
            toggleAdjustPlacement: { viewModel.toggleTextureAdjust() },
            adjustPlacement: { viewModel.adjustTexture($0) },
            endStroke: { viewModel.endTextureStroke() },
            setView: { viewModel.setTextureView($0) },
            openUvEditor: { viewModel.openTextureUvEditor() },
            uv: textureUvActions
        )
    }

    private var textureUvActions: TextureUvActions {
        TextureUvActions(
            close: { viewModel.closeTextureUvEditor() },
            expand: { viewModel.expandTextureUvEditor() },
            command: { viewModel.textureUvCommand($0, $1) },
            setBackground: { viewModel.setTextureUvBackground($0) },
            setSelectMode: { viewModel.setTextureUvSelectMode($0) },
            setMarkSeams: { viewModel.setTextureUvMarkSeams($0) },
            setSeamPath: { viewModel.setTextureUvSeamPath($0) },
            toggleSnap: { viewModel.toggleTextureUvSnap() },
            select: { viewModel.selectTextureIslands($0, $1) },
            drag: { viewModel.dragTextureIslands($0, $1) },
            editVertices: { viewModel.editTextureUvVertices($0, $1) },
            pickTexture: { if let slot = viewModel.state.painting?.texture?.activeSlot { viewModel.pickTexture(slot) } }
        )
    }

    private var layerActions: LayerEditingActions {
        LayerEditingActions(
            toggle: { viewModel.toggleLayerEditing() },
            close: { viewModel.closeLayerEditing() },
            press: { viewModel.pressLayerBar($0) },
            move: { viewModel.moveLayerBar($0) },
            release: { viewModel.releaseLayerBar() },
            setAction: { viewModel.setLayerEditAction($0) },
            setBandWidth: { viewModel.setLayerBandWidth($0) },
            setAdaptiveQuality: { viewModel.setAdaptiveQuality($0) },
            adaptive: { viewModel.adaptiveLayers() },
            setSmoothRadius: { viewModel.setSmoothRadius($0) },
            setKeepMin: { viewModel.setKeepMin($0) },
            smooth: { viewModel.smoothLayers() },
            reset: { viewModel.resetLayers() }
        )
    }

    private var simplifyActions: SimplifyActions {
        SimplifyActions(
            setUseCount: { viewModel.setSimplifyUseCount($0) },
            setReduction: { viewModel.setSimplifyReduction($0) },
            setDecimateRatio: { viewModel.setSimplifyDecimateRatio($0) },
            setWireframe: { viewModel.setSimplifyWireframe($0) },
            apply: { viewModel.applySimplify() },
            cancel: { viewModel.closeSimplify() }
        )
    }
}

/// What a painting tool does while it is open (GLGizmoPainterBase).
final class PaintingActions: @unchecked Sendable {
    /// A touch of the finger, as rays in world coordinates: where it is, then its path back to its last touch; [starts] for the first of a stroke.
    let paint: (_ rays: [PaintRay], _ starts: Bool) -> Void
    /// The state the finger paints ([PaintState]); for colour, the filament.
    let setState: (Int) -> Void
    let setRadius: (Double) -> Void
    let setTool: (PaintTool) -> Void
    let setFillAngle: (Double) -> Void
    /// "Highlight overhang areas" and "On highlighted overhangs only".
    let setHighlightAngle: (Double) -> Void
    let setOverhangsOnly: (Bool) -> Void
    /// The seam tool's "Vertical".
    let setVerticalOnly: (Bool) -> Void
    /// The gap fill's area and its "Perform".
    let setGapArea: (Double) -> Void
    let fillGaps: () -> Void
    /// "Enable painted fuzzy skin for this object" of the fuzzy skin tool's warning.
    let enableFuzzySkin: () -> Void
    /// "Erase all".
    let clear: () -> Void
    let close: () -> Void
    /// The plane the 3D view placed the tool's clipper at, following the canvas section view.
    let sectionPlane: (_ normal: Vector3, _ offset: Double) -> Void
    /// The colour tool's "Horizontal", "Edge detection" and the height range's height.
    let setHorizontalOnly: (Bool) -> Void
    let setEdgeDetection: (Bool) -> Void
    let setCursorHeight: (Double) -> Void
    /// "Remap filaments": a filament's target, "Reset" and "Remap".
    let setRemap: (_ source: Int, _ target: Int) -> Void
    let resetRemap: () -> Void
    let remap: () -> Void

    init(
        paint: @escaping (_ rays: [PaintRay], _ starts: Bool) -> Void,
        setState: @escaping (Int) -> Void,
        setRadius: @escaping (Double) -> Void,
        setTool: @escaping (PaintTool) -> Void,
        setFillAngle: @escaping (Double) -> Void,
        setHighlightAngle: @escaping (Double) -> Void,
        setOverhangsOnly: @escaping (Bool) -> Void,
        setVerticalOnly: @escaping (Bool) -> Void,
        setGapArea: @escaping (Double) -> Void,
        fillGaps: @escaping () -> Void,
        enableFuzzySkin: @escaping () -> Void,
        clear: @escaping () -> Void,
        close: @escaping () -> Void,
        sectionPlane: @escaping (_ normal: Vector3, _ offset: Double) -> Void = { _, _ in },
        setHorizontalOnly: @escaping (Bool) -> Void = { _ in },
        setEdgeDetection: @escaping (Bool) -> Void = { _ in },
        setCursorHeight: @escaping (Double) -> Void = { _ in },
        setRemap: @escaping (_ source: Int, _ target: Int) -> Void = { _, _ in },
        resetRemap: @escaping () -> Void = {},
        remap: @escaping () -> Void = {}
    ) {
        self.paint = paint
        self.setState = setState
        self.setRadius = setRadius
        self.setTool = setTool
        self.setFillAngle = setFillAngle
        self.setHighlightAngle = setHighlightAngle
        self.setOverhangsOnly = setOverhangsOnly
        self.setVerticalOnly = setVerticalOnly
        self.setGapArea = setGapArea
        self.fillGaps = fillGaps
        self.enableFuzzySkin = enableFuzzySkin
        self.clear = clear
        self.close = close
        self.sectionPlane = sectionPlane
        self.setHorizontalOnly = setHorizontalOnly
        self.setEdgeDetection = setEdgeDetection
        self.setCursorHeight = setCursorHeight
        self.setRemap = setRemap
        self.resetRemap = resetRemap
        self.remap = remap
    }

    static let none = PaintingActions(
        paint: { _, _ in }, setState: { _ in }, setRadius: { _ in }, setTool: { _ in }, setFillAngle: { _ in },
        setHighlightAngle: { _ in }, setOverhangsOnly: { _ in }, setVerticalOnly: { _ in }, setGapArea: { _ in },
        fillGaps: {}, enableFuzzySkin: {}, clear: {}, close: {}
    )
}

/// OrcaSlicer's Prepare page: the 3D plate view, edge to edge, with the model
/// toolbar and the notifications over it. The sidebar belongs to the app shell.
struct PrepareScreen: View {
    private let state: PrepareUiState
    private let layout: OrcaWindowLayout
    private let onAddModel: () -> Void
    private let onAddCalibrationCube: () -> Void
    private let onSelectObject: (Int?) -> Void
    private let onMoveWipeTower: (Double, Double) -> Void
    private let onTogglePainting: (PaintKind) -> Void
    private let paintingActions: PaintingActions
    private let onPlaceObject: (Int, Transform3, Manipulation) -> Void
    private let onPlaceObjects: ([(first: Int, second: Transform3)], Manipulation) -> Void
    private let onSetAutoDrop: (_ index: Int, _ enabled: Bool) -> Void
    private let onDeleteObject: (_ index: Int) -> Void
    private let objectMenuActions: PrepareObjectMenuActions
    private let onPaste: () -> Void
    private let onToggleGizmo: (PlateGizmo) -> Void
    private let onCloseGizmo: () -> Void
    private let onSetPosition: (_ axis: Int, _ value: Double) -> Void
    private let onAutoOrient: () -> Void
    private let onAddInstance: () -> Void
    private let onRemoveInstance: () -> Void
    private let arrangeActions: ArrangeActions
    private let rotationActions: RotationActions
    private let scaleActions: ScaleActions
    private let onSlice: () -> Void
    private let onCancelSlicing: () -> Void
    private let onDismissProblem: () -> Void
    private let notificationActions: NotificationActions
    /// The info notification's " (Repair)".
    private let onRepairObject: () -> Void
    /// "Jump to" of a validation notification.
    private let onJumpTo: (ValidationNotice) -> Void
    private let onSliceModeChange: (SliceMode) -> Void
    private let onUndo: () -> Void
    private let onRedo: () -> Void
    private let plateMenuActions: PlateMenuActions
    private let simplifyActions: SimplifyActions
    private let plateActions: PlateActions
    private let cutActions: CutActions
    private let layerActions: LayerEditingActions
    private let textActions: TextActions
    private let textFamilies: [TextFontFamily]
    private let svgActions: SvgActions
    private let measureActions: MeasureActions
    private let brimEarsActions: BrimEarsActions
    private let textureActions: TextureActions
    private let meshBooleanActions: MeshBooleanActions
    private let assemblyActions: AssemblyActions
    private let assemblyViewActions: AssemblyViewActions
    private let canvas: CanvasPreferences
    /// An item of the canvas's View menu, which OrcaSlicer.conf keeps.
    private let onSetCanvas: (_ key: String, _ value: String) -> Void
    /// The canvas section view's button and window, and the direction the 3D view aimed it along.
    private let sectionActions: SectionViewActions
    private let onSectionAim: (Vector3) -> Void
    /// The canvas menu's "X-Ray" (Plater::toggle_show_xray()).
    private let onToggleXray: () -> Void
    /// The move window's coordinates, and its "Translate(Relative)" in object coordinates.
    private let onSetMoveObjectCoordinates: (Bool) -> Void
    private let onTranslateInObject: (_ axis: Int, _ value: Double) -> Void
    /// A gizmo or a finger moved the selected volume of the copy at index by a change in the world.
    private let onPlaceVolume: (_ index: Int, _ change: Transform3, _ manipulation: VolumeManipulation) -> Void
    /// The 3D view found the smallest sphere around a group of copies, for the rotation window.
    private let onGroupSphere: (BoundingSphere?) -> Void
    /// The selection mode's Ctrl click on a copy, and the copies its rectangle covers.
    private let onToggleSelected: (Int) -> Void
    private let onAddToSelection: (Set<Int>) -> Void
    /// A double tap of the 3D view: the settings switch to the selected object, or to the global ones.
    private let onDoubleTap: () -> Void
    /// Documents dropped on the 3D view, with the copy at the drop and where it was hit, or the bed's point there.
    private let onDropFiles: (_ documents: [String], _ copy: Int?, _ hit: SurfaceHit?, _ bedPoint: Point2?) -> Void
    /// The window has the height for the gizmos' column of a wide canvas; a phone in landscape keeps one row.
    private let tall: Bool
    /// iOS: the page is the workspace's tab shown. The workspace keeps the page
    /// under its other tabs, where the Android version composes it only while
    /// it shows: its keys are its own, and its canvas takes the keyboard
    /// focus, while it is.
    private let visible: Bool

    // GLCanvas3D's wxGLCanvas, which holds the keyboard focus as the page shows and as it is pressed.
    @State private var shortcutCanvas = rememberShortcutCanvas(.prepare)
    @State private var viewCamera = rememberPlateViewCamera()
    @State private var objectMenu: ObjectMenu?
    // _render_assemble_info(): the size of the assembly view's selection, which its view tells.
    @State private var assemblySelection: Vector3?
    // Where a finger held empty space, and the plate there (null off the plates).
    @State private var plateMenu: (position: CGPoint, plate: Int?)?
    @State private var askingCopies: Int?
    @State private var cloning: Int?
    @State private var addingPart: (index: Int, type: VolumeType, at: CGPoint)?
    // wxEVT_DATAVIEW_ITEM_ACTIVATED of a row of the object list: the camera frames the selection.
    @State private var zoomedToSelection: Int
    // Plater::new_project() frames the bed, load_project() every plate, both from the front and above.
    @State private var projectViewed: Int
    @State private var renamingPlate: Int?
    // The keys a phone has not: taps add to the selection, and a finger over empty space draws a rectangle.
    @State private var selectionMode = false
    // The part menu's Rename: the volume, with the name it has.
    @State private var renamingVolume: (volume: ObjectPartId, name: String)?
    // Plater::select_plate_by_hover_id(), action 5: the plate is selected, then its settings open.
    @State private var customizingPlate: Int?
    // Plater::on_imex_ghost_click(): the physical head of the ghost a finger tapped.
    @State private var tappedGhost: Int?
    // GLCanvas3D::handle_sidebar_focus_event(): the field of the move, rotate or scale window being edited, by its row and axis.
    @State private var sidebarField: (field: SidebarField, axis: Int)?
    // A tool's window keeps folded while the engine rewrites the volume it works on,
    // when the window leaves the screen for a moment; it opens unfolded again.
    @State private var toolWindowFolds: [String: Bool] = [:]
    // The bottoms of the controls at the top and the top of those at the
    // bottom, between which the variable layer height bar stands.
    @State private var topControlsBottom: CGFloat = 0
    @State private var navigatorBottom: CGFloat = 0
    @State private var bottomControlsTop = CGFloat.nan
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.documentReference) private var documentReference

    init(
        state: PrepareUiState,
        layout: OrcaWindowLayout,
        onAddModel: @escaping () -> Void,
        onAddCalibrationCube: @escaping () -> Void,
        onSelectObject: @escaping (Int?) -> Void,
        onMoveWipeTower: @escaping (Double, Double) -> Void,
        onTogglePainting: @escaping (PaintKind) -> Void,
        paintingActions: PaintingActions,
        onPlaceObject: @escaping (Int, Transform3, Manipulation) -> Void,
        onPlaceObjects: @escaping ([(first: Int, second: Transform3)], Manipulation) -> Void,
        onSetAutoDrop: @escaping (_ index: Int, _ enabled: Bool) -> Void,
        onDeleteObject: @escaping (_ index: Int) -> Void,
        objectMenuActions: PrepareObjectMenuActions,
        onPaste: @escaping () -> Void,
        onToggleGizmo: @escaping (PlateGizmo) -> Void,
        onCloseGizmo: @escaping () -> Void,
        onSetPosition: @escaping (_ axis: Int, _ value: Double) -> Void,
        onAutoOrient: @escaping () -> Void,
        onAddInstance: @escaping () -> Void,
        onRemoveInstance: @escaping () -> Void,
        arrangeActions: ArrangeActions,
        rotationActions: RotationActions,
        scaleActions: ScaleActions,
        onSlice: @escaping () -> Void,
        onCancelSlicing: @escaping () -> Void,
        onDismissProblem: @escaping () -> Void,
        notificationActions: NotificationActions = NotificationActions.none,
        onRepairObject: @escaping () -> Void = {},
        onJumpTo: @escaping (ValidationNotice) -> Void = { _ in },
        onSliceModeChange: @escaping (SliceMode) -> Void = { _ in },
        onUndo: @escaping () -> Void = {},
        onRedo: @escaping () -> Void = {},
        plateMenuActions: PlateMenuActions = PlateMenuActions.none,
        simplifyActions: SimplifyActions = SimplifyActions.none,
        plateActions: PlateActions = PlateActions.none,
        cutActions: CutActions = CutActions.none,
        layerActions: LayerEditingActions = LayerEditingActions.none,
        textActions: TextActions = TextActions.none,
        textFamilies: [TextFontFamily] = [],
        svgActions: SvgActions = SvgActions.none,
        measureActions: MeasureActions = MeasureActions.none,
        brimEarsActions: BrimEarsActions = BrimEarsActions.none,
        textureActions: TextureActions = TextureActions.none,
        meshBooleanActions: MeshBooleanActions = MeshBooleanActions.none,
        assemblyActions: AssemblyActions = AssemblyActions.none,
        assemblyViewActions: AssemblyViewActions = AssemblyViewActions.none,
        canvas: CanvasPreferences = CanvasPreferences(),
        onSetCanvas: @escaping (_ key: String, _ value: String) -> Void = { _, _ in },
        sectionActions: SectionViewActions = SectionViewActions.none,
        onSectionAim: @escaping (Vector3) -> Void = { _ in },
        onToggleXray: @escaping () -> Void = {},
        onSetMoveObjectCoordinates: @escaping (Bool) -> Void = { _ in },
        onTranslateInObject: @escaping (_ axis: Int, _ value: Double) -> Void = { _, _ in },
        onPlaceVolume: @escaping (_ index: Int, _ change: Transform3, _ manipulation: VolumeManipulation) -> Void = { _, _, _ in },
        onGroupSphere: @escaping (BoundingSphere?) -> Void = { _ in },
        onToggleSelected: @escaping (Int) -> Void = { _ in },
        onAddToSelection: @escaping (Set<Int>) -> Void = { _ in },
        onDoubleTap: @escaping () -> Void = {},
        onDropFiles: @escaping (_ documents: [String], _ copy: Int?, _ hit: SurfaceHit?, _ bedPoint: Point2?) -> Void = { _, _, _, _ in },
        tall: Bool = true,
        visible: Bool = true
    ) {
        self.state = state
        self.layout = layout
        self.onAddModel = onAddModel
        self.onAddCalibrationCube = onAddCalibrationCube
        self.onSelectObject = onSelectObject
        self.onMoveWipeTower = onMoveWipeTower
        self.onTogglePainting = onTogglePainting
        self.paintingActions = paintingActions
        self.onPlaceObject = onPlaceObject
        self.onPlaceObjects = onPlaceObjects
        self.onSetAutoDrop = onSetAutoDrop
        self.onDeleteObject = onDeleteObject
        self.objectMenuActions = objectMenuActions
        self.onPaste = onPaste
        self.onToggleGizmo = onToggleGizmo
        self.onCloseGizmo = onCloseGizmo
        self.onSetPosition = onSetPosition
        self.onAutoOrient = onAutoOrient
        self.onAddInstance = onAddInstance
        self.onRemoveInstance = onRemoveInstance
        self.arrangeActions = arrangeActions
        self.rotationActions = rotationActions
        self.scaleActions = scaleActions
        self.onSlice = onSlice
        self.onCancelSlicing = onCancelSlicing
        self.onDismissProblem = onDismissProblem
        self.notificationActions = notificationActions
        self.onRepairObject = onRepairObject
        self.onJumpTo = onJumpTo
        self.onSliceModeChange = onSliceModeChange
        self.onUndo = onUndo
        self.onRedo = onRedo
        self.plateMenuActions = plateMenuActions
        self.simplifyActions = simplifyActions
        self.plateActions = plateActions
        self.cutActions = cutActions
        self.layerActions = layerActions
        self.textActions = textActions
        self.textFamilies = textFamilies
        self.svgActions = svgActions
        self.measureActions = measureActions
        self.brimEarsActions = brimEarsActions
        self.textureActions = textureActions
        self.meshBooleanActions = meshBooleanActions
        self.assemblyActions = assemblyActions
        self.assemblyViewActions = assemblyViewActions
        self.canvas = canvas
        self.onSetCanvas = onSetCanvas
        self.sectionActions = sectionActions
        self.onSectionAim = onSectionAim
        self.onToggleXray = onToggleXray
        self.onSetMoveObjectCoordinates = onSetMoveObjectCoordinates
        self.onTranslateInObject = onTranslateInObject
        self.onPlaceVolume = onPlaceVolume
        self.onGroupSphere = onGroupSphere
        self.onToggleSelected = onToggleSelected
        self.onAddToSelection = onAddToSelection
        self.onDoubleTap = onDoubleTap
        self.onDropFiles = onDropFiles
        self.tall = tall
        self.visible = visible
        _zoomedToSelection = State(initialValue: state.zoomToSelection)
        _projectViewed = State(initialValue: state.projectResets)
    }

    var body: some View {
        // OrcaSlicer's "Embossed text", the text a new text starts with.
        let defaultText = catalog.translate("Embossed text")
        // Plater::set_number_of_copies() asks first; the shapes of a part are a sheet.
        let askedCopies = askingCopies.flatMap { state.sceneCopies.getOrNull($0)?.plateObject.instances.count }
        // The plate tab's "Customize" of a filament sequence opens the dialog with the sequences alone.
        let sequencesOnly = customizingPlate == nil && state.layerSequencePrompt
        let customized = (customizingPlate ?? (sequencesOnly ? state.currentPlate : nil)).flatMap { $0 == state.currentPlate && state.canEditPlate ? $0 : nil }
        OrcaCanvas {
            // Previews have no OpenGL; they show the canvas colour.
            if !isRunningForPreviews {
                plateView(defaultText)
                    .measureScaleDialog(
                        distance: state.measure?.editingDistance,
                        imperial: canvas.imperialUnits,
                        onScale: measureActions.scale,
                        onCancel: measureActions.cancelScale
                    )
            }
            controls(defaultText)
        }
        // iOS: the center of mass details stand over the page's controls, as Compose's Popup does.
        .centerOfMassDetailsHost()
        .shortcutCanvas(shortcutCanvas)
        // LaunchedEffect(canvas) { canvas.requestFocus() } of a page composed as it shows:
        // iOS keeps the page under the other tabs, and the canvas takes the focus as its tab shows again.
        .onChange(of: visible) {
            if visible { shortcutCanvas.requestFocus() }
        }
        .prepareShortcuts(state: state, canvas: canvas, camera: viewCamera, actions: shortcutActions, enabled: visible)
        .renameDialog(
            name: renamingVolume?.name,
            onDismiss: { renamingVolume = nil },
            onRename: { [renamingVolume] newName in
                self.renamingVolume = nil
                if let volume = renamingVolume?.volume { objectMenuActions.part?.rename(volume, newName) }
            }
        )
        .cloneDialog(
            isPresented: cloning != nil,
            autoArrange: canvas.autoArrange,
            onDismiss: { cloning = nil },
            onFill: { [cloning] in
                self.cloning = nil
                if let index = cloning { objectMenuActions.fillBed(index) }
            },
            onClone: { [cloning] count, arrange in
                self.cloning = nil
                if let index = cloning { objectMenuActions.clone(index, count, arrange) }
            }
        )
        .numberOfInstancesDialog(
            current: askedCopies,
            onDismiss: { askingCopies = nil },
            onConfirm: { [askingCopies] number in
                self.askingCopies = nil
                if let index = askingCopies { objectMenuActions.setNumberOfInstances(index, number) }
            }
        )
        // Kotlin forgets the question as it finds the copy gone.
        .onChange(of: askingCopies != nil && askedCopies == nil, initial: true) { _, gone in
            if gone { askingCopies = nil }
        }
        .plateNameDialog(
            name: renamingPlate.map { state.plateNames.getOrNull($0) ?? "" },
            onDismiss: { renamingPlate = nil },
            onConfirm: { [renamingPlate] name in
                self.renamingPlate = nil
                if let index = renamingPlate { plateActions.rename(index, name) }
            }
        )
        .plateSettingsSheet(
            isPresented: customized != nil,
            name: customized.flatMap { state.plateNames.getOrNull($0) } ?? "",
            choice: state.plateSettings,
            bedTypes: state.bedTypes,
            bedTypeSelectable: state.plateBedTypeSelectable,
            filamentColors: state.filamentColors.map(rgbaColor),
            spiralOn: state.spiralVaseMode,
            i3: state.printerI3,
            onlyLayerSequence: sequencesOnly,
            imexModes: state.imexModes,
            imexMode: state.plateImexMode,
            onImexMode: plateActions.imexMode,
            onDismiss: { name in
                customizingPlate = nil
                plateActions.cancelSettings()
                if let index = customized { plateActions.rename(index, name) }
            },
            onConfirm: { name, choice, agreed in
                customizingPlate = nil
                plateActions.settings(choice, agreed)
                if let index = customized { plateActions.rename(index, name) }
            }
        )
        // _render_imex_ghost_tooltip()'s self-heal: a ghost that is gone takes its tooltip with it.
        .onChange(of: tappedGhost.map { state.imexGhostTooltips[$0] == nil } == true, initial: true) { _, gone in
            if gone { tappedGhost = nil }
        }
        .imexGhostSheet(
            tooltip: tappedGhost.flatMap { state.imexGhostTooltips[$0] },
            enabled: state.canEditPlate,
            onPick: { [tappedGhost] slot in
                self.tappedGhost = nil
                if let head = tappedGhost, let tooltip = state.imexGhostTooltips[head] { plateActions.imexHeadFilament(tooltip.head, slot) }
            },
            onDismiss: { tappedGhost = nil }
        )
        .partShapeSheet(
            type: addingPart?.type,
            onDismiss: { addingPart = nil },
            onChoose: { [addingPart] shape, name in
                self.addingPart = nil
                if let part = addingPart { objectMenuActions.addPart(part.index, shape, part.type, name) }
            },
            // append_menu_item_add_text(): where the finger held the object, or beside it on a miss.
            onText: { [addingPart] in
                self.addingPart = nil
                if let part = addingPart { textActions.add(part.index, part.type, viewCamera.surfaceHit(part.index, part.at), nil, defaultText) }
            },
            onSvg: { [addingPart] in
                self.addingPart = nil
                if let part = addingPart {
                    svgActions.choose(part.index, part.type, viewCamera.surfaceHit(part.index, part.at), nil)
                    svgActions.pickFile()
                }
            },
            onLoad: { [addingPart] in
                self.addingPart = nil
                if let part = addingPart { objectMenuActions.loadPart(part.index, part.type) }
            }
        )
        // The object list's "Add part" > "Text": the canvas places it on the
        // object's first copy, as the desktop app does without a mouse position.
        .onChange(of: state.embossRequest, initial: true) {
            guard case .add(let request) = state.embossRequest else { return }
            let mesh = request.mesh
            let copy = mesh.map { mesh in state.sceneCopies.firstIndex { $0.id == PlateInstanceId(mesh: mesh, instance: 0) } ?? -1 } ?? -1
            let hit = copy >= 0 ? viewCamera.surfaceHit(copy) : nil
            // An object of its own goes under the centre of the view.
            let bedPoint = mesh == nil ? viewCamera.bedPoint() : nil
            if request.kind == .svg {
                // choose_svg_file() first.
                svgActions.chooseRequested(request, hit, bedPoint)
                svgActions.pickFile()
            } else {
                textActions.addRequested(request, hit, bedPoint, defaultText)
            }
        }
        .onChange(of: state.zoomToSelection, initial: true) {
            if state.zoomToSelection == zoomedToSelection { return }
            zoomedToSelection = state.zoomToSelection
            viewCamera.zoomToSelection()
        }
        .onChange(of: state.projectResets, initial: true) {
            if state.projectResets == projectViewed { return }
            projectViewed = state.projectResets
            viewCamera.projectView(allPlates: state.projectOpened)
        }
        // The phone's Back leaves the assembly view as its "Return" does; an open tool takes it first.
        // The desktop measuring tool's Esc: the phone's Back drops the last selection, and with none closes the tool.
        // iOS: no BackHandler. The page is a tab of the workspace, the root of
        // the app, and iOS has no Back there: the assembly view leaves by its
        // "Return", the measuring tool by its own buttons.
    }

    /// OrcaSlicer's keys on the canvas, through the actions the toolbar, the menus and the tools' windows run.
    private var shortcutActions: PrepareShortcutActions {
        PrepareShortcutActions(
            selectObject: onSelectObject,
            deleteObject: onDeleteObject,
            objectMenu: objectMenuActions,
            paste: onPaste,
            plateMenu: plateMenuActions,
            plate: plateActions,
            arrange: arrangeActions,
            autoOrient: onAutoOrient,
            addInstance: onAddInstance,
            removeInstance: onRemoveInstance,
            undo: onUndo,
            redo: onRedo,
            toggleGizmo: onToggleGizmo,
            closeGizmo: onCloseGizmo,
            togglePainting: onTogglePainting,
            painting: paintingActions,
            cut: cutActions,
            text: textActions,
            svg: svgActions,
            measure: measureActions,
            assembly: assemblyActions,
            assemblyView: assemblyViewActions,
            brimEars: brimEarsActions,
            meshBoolean: meshBooleanActions,
            simplify: simplifyActions,
            setCanvas: onSetCanvas,
            askClone: { cloning = $0 },
            section: sectionActions,
            askPlateName: { renamingPlate = $0 }
        )
    }

    /// GLCanvas3D::handle_sidebar_focus_event(): the field of a gizmo window being edited, or no longer.
    private func onFieldFocus(_ field: SidebarField, _ axis: Int, _ focused: Bool) {
        if focused {
            sidebarField = (field: field, axis: axis)
        } else if let current = sidebarField, current.field == field, current.axis == axis {
            sidebarField = nil
        }
    }

    @ViewBuilder
    private func plateView(_ defaultText: String) -> some View {
        let untitled = catalog.translate("Untitled")
        PlateView(
            plate: state.plate,
            objects: state.sceneObjects,
            wipeTower: state.wipeTower,
            filamentColors: state.filamentColors,
            builtWipeTower: state.builtWipeTower,
            onMoveWipeTower: onMoveWipeTower,
            painting: state.painting.map {
                // The brush alone keeps to a column or a row (ToolType::BRUSH).
                PaintingView(
                    mesh: $0.mesh,
                    kind: $0.kind,
                    overhangAngle: $0.highlightAngle,
                    verticalOnly: $0.verticalOnly && $0.brushing,
                    section: state.paintSection,
                    horizontalOnly: $0.horizontalOnly && $0.brushing,
                    cursor: $0.cursor
                )
            },
            onPaint: paintingActions.paint,
            // The texture tool's view follows a stroke once it ends, and its "Adjust placement" handle.
            onPaintEnd: textureActions.endStroke,
            textureAdjust: state.textureAdjust,
            onTextureAdjust: textureActions.adjustPlacement,
            textureView: state.textureView,
            cut: state.cut.flatMap { mode in mode.plane.map { plane in cutView(mode, plane) } },
            onCutPlane: cutActions.setPlane,
            onFlipCutPlane: cutActions.flip,
            onCutConnector: cutActions.connectors.event,
            onCutPart: cutActions.selectPart,
            onCutLine: cutActions.line,
            onPixelSize: cutActions.pixelSize,
            selectedObject: state.selectedObject,
            selectedObjects: state.selectedObjects,
            gizmo: state.gizmo,
            flatteningPlanes: state.flatteningPlanes,
            wireframes: state.wireframes,
            editable: state.canEditPlate,
            onSelectObject: onSelectObject,
            onSelectVolume: assemblyViewActions.selectVolume,
            onDoubleTapVolume: textActions.openByDoubleTap,
            onDoubleTap: onDoubleTap,
            selectionMode: selectionMode && state.assemblyView == nil,
            onToggleObject: onToggleSelected,
            onAddObjects: onAddToSelection,
            onPlaceObject: onPlaceObject,
            // GLCanvas3D::on_mouse(): no menu while a tool is open.
            onOpenObjectMenu: { index, position in if !state.toolOpen { objectMenu = ObjectMenu(index: index, position: position) } },
            onPlaceObjects: onPlaceObjects,
            contentDescription: PrepareStrings.plateView,
            onOpenPlateMenu: { position, plate in
                if !state.toolOpen {
                    // A right click on empty space deselects all first, then the canvas's menu shows.
                    if state.selectedObject != nil || !state.selectedObjects.isEmpty { onSelectObject(nil) }
                    plateMenu = (position: position, plate: plate)
                }
            },
            plateOrigins: state.plateOrigins,
            currentPlate: state.currentPlate,
            onSelectPlate: plateActions.select,
            plateNames: state.plateNames.map { $0.ifEmpty(untitled) },
            plateImexModes: state.plateImexModes,
            orbitSpeed: canvas.orbitSpeed,
            freeCamera: canvas.freeCamera,
            zoomToFingers: canvas.zoomToMouse,
            antialiasingSamples: canvas.antialiasingSamples,
            // The FPS overlay under the toolbar's left end, beside the gizmos' column of a wide canvas;
            // the navigator takes the top right corner.
            graphics: PlateGraphics(
                fxaa: canvas.fxaa,
                fpsCap: canvas.fpsCap,
                fpsOverlay: canvas.fpsOverlay,
                fpsAlignment: .topLeading,
                fpsPadding: EdgeInsets(top: CanvasNavigatorTop, leading: layout.wide && tall ? OrcaSidebarToggleSpace : CanvasMargin, bottom: 0, trailing: 0)
            ),
            options: PlateViewOptions(
                perspective: canvas.perspective,
                autoPerspective: canvas.autoPerspective,
                axes: canvas.axes,
                gridlines: canvas.gridlines,
                outline: canvas.outline,
                // GLCanvas3D::_is_realistic_view_enabled(): Prepare follows the umbrella toggle alone.
                realistic: canvas.realistic,
                phong: canvas.phong,
                shadows: canvas.shadows,
                ssao: canvas.ssao,
                gloss: canvas.realisticGloss,
                xray: state.xray
            ),
            onPerspectiveChange: { onSetCanvas(AppConfigKeys.usePerspectiveCamera, String($0)) },
            camera: viewCamera,
            overhangNormalZ: canvas.overhang ? state.overhangNormalZ : nil,
            labels: canvas.labels ? objectLabels(state, catalog) : [:],
            smoothNormals: canvas.smoothNormals,
            // _render_sequential_clearance(): with no gizmo open, or the move, rotation or scale gizmo.
            clearance: clearanceShown(state) ? state.clearance : nil,
            layerRangeHint: state.layerRangeHint,
            sidebarHint: sidebarField.flatMap { sidebarHintOf(state, $0.field, $0.axis) },
            printsByObject: state.sequentialPrint != nil,
            sequentialPrint: state.sequentialPrint,
            copyClearances: clearanceShown(state) ? state.copyClearances : [],
            bedType: state.bedType,
            calibrationLogo: true,
            selectionCoordinates: state.selectionCoordinates,
            gizmoRunning: state.toolOpen,
            // GLCanvas3D::_render_imex_ghosts() of the current plate, whose tap is the ghost's click.
            imexGhosts: state.assemblyView == nil ? state.imexGhosts : nil,
            // PartPlate::render_exclusion_volume_previews(), whole with Plater::are_collision_volumes_shown().
            exclusion: exclusion,
            onImexGhostTap: { head in tappedGhost = head },
            // GLCanvas3D::CenterOfMass while "Center of mass" is on; a tap on a marker shows its details.
            centerOfMass: canvas.centerOfMass ? state.centerOfMass : nil,
            centerOfMassDetails: { details, close in AnyView(CenterOfMassDetailsPanel(details: details, onClose: close)) },
            layerEditing: state.layerEditing?.view(),
            // SurfaceDrag: the text the tool is open on follows a finger over its object.
            textDrag: state.text.flatMap { $0.busy ? nil : embossDragOf($0.volume, $0.described, keepUp: true, state.sceneCopies) }
                ?? state.svg.flatMap { $0.busy ? nil : embossDragOf($0.volume, $0.described, keepUp: $0.keepUp, state.sceneCopies) },
            onTextDragged: { placement in if state.text != nil { textActions.drag(placement) } else { svgActions.drag(placement) } },
            onTextTurned: { turn in if state.text != nil { textActions.turn(turn) } else { svgActions.turn(turn) } },
            measure: state.measure.map { mode in
                MeasureView(
                    copies: state.measuredCopies,
                    volumes: state.measuredVolumes,
                    pointSelection: mode.pointSelection,
                    hover: mode.hover,
                    measurement: mode.measurement,
                    imperial: canvas.imperialUnits,
                    units: catalog.translate(canvas.imperialUnits ? "in" : "mm"),
                    // m_hit_different_volumes.size() < 2 in the 3D view; the assembly view
                    // offers none, as do_scale() would write the scaled assemble transformation onto the plate.
                    editToScale: mode.measurement.hitVolumes < 2 && state.assemblyView == nil,
                    editToScaleDescription: catalog.translate("Edit to scale"),
                    editingDistance: mode.editingDistance != nil,
                    faceToFace: mode.assembly == .faceFace
                )
            },
            onMeasure: measureActions.touch,
            onEditMeasureDistance: measureActions.editDistance,
            brimEars: state.brimEars.flatMap { mode in brimEarsViewOf(state, mode) },
            onBrimEars: brimEarsActions.touch,
            meshBoolean: state.meshBoolean.map { mode in
                let target = state.sceneCopies.first { $0.id == mode.copy }?.plateObject
                return MeshBooleanView(
                    copy: mode.copy,
                    source: mode.source.flatMap { target?.volumeAt($0)?.mesh.value },
                    tool: mode.tool.flatMap { target?.volumeAt($0)?.mesh.value }
                )
            },
            onMeshBooleanPick: meshBooleanActions.pick,
            moveFrame: state.gizmo == .move || state.gizmo == .scale ? state.moveFrame : nil,
            assembly: state.assemblyView.map {
                AssemblyView(
                    explosionRatio: $0.explosionRatio,
                    hidden: $0.hidden,
                    section: $0.section,
                    partSelection: $0.partSelection
                )
            },
            onAssemblySelection: { assemblySelection = $0 },
            onPlaceInAssembly: assemblyViewActions.place,
            onAssemblySection: assemblyViewActions.sectionPlane,
            canvasSection: state.canvasSection,
            onSectionAim: onSectionAim,
            selectedVolume: state.selectedVolume?.mesh.value,
            highlightedVolumes: state.highlightedVolumes,
            selectedVolumeSphere: state.volumeSphere,
            groupUniformScale: state.group?.uniformOnly == true,
            onGroupSphere: onGroupSphere,
            selectedVolumeScale: state.volumeScale,
            onPaintSection: paintingActions.sectionPlane,
            onPlaceVolume: onPlaceVolume,
            onPress: { shortcutCanvas.requestFocus() },
            onToolWheel: { wheel in toolWheel(wheel, state, shortcutActions) }
        )
        // TextureProjectorFrame: the texture tool's projection frame, over the 3D view.
        .overlay {
            if let texture = state.painting?.texture, let frame = texture.frame {
                TextureProjectionFrameOverlay(frame: frame, image: texture.active?.image?.value, onFrame: textureActions.setFrame)
            }
        }
        // The canvas runs under the system bars, and under the keyboard.
        .ignoresSafeArea(edges: [.bottom, .horizontal])
        .orcaContextMenu(
            expanded: plateMenu != nil,
            position: intOffset(plateMenu?.position ?? .zero),
            onDismissRequest: { plateMenu = nil }
        ) {
            if let menu = plateMenu {
                plateMenuItems(menu.position, menu.plate, defaultText)
            }
        }
        .orcaContextMenu(
            expanded: objectMenu.map { state.sceneCopies.getOrNull($0.index) != nil } == true,
            position: intOffset(objectMenu?.position ?? .zero),
            onDismissRequest: { objectMenu = nil }
        ) {
            if let menu = objectMenu {
                objectMenuItems(menu)
            }
        }
        // PlaterDropTarget: documents another app drags onto the 3D view (split screen, a desktop
        // mode). The copy under the drop is the one a ray through it hits nearest the camera.
        //
        // iOS: the drop's items give their files (DroppedFiles), the Files app's where they lie,
        // which come in once loaded; the copy under the drop is found as it is dropped.
        .onDrop(of: DroppedFiles.types, isTargeted: nil) { providers, location in
            if providers.isEmpty { return false }
            // The view's pixels, as the camera takes them.
            let at = CGPoint(x: location.x * displayScale, y: location.y * displayScale)
            let eye = viewCamera.eye()?.position
            let hits = (0..<state.sceneCopies.count).compactMap { copy in viewCamera.surfaceHit(copy, at).map { (copy: copy, surface: $0) } }
            let hit = hits.min { first, second in
                func distance(_ surface: SurfaceHit) -> Double {
                    let position = surface.position
                    return eye.map { hypot(hypot(position.x - $0.x, position.y - $0.y), position.z - $0.z) } ?? 0.0
                }
                return distance(first.surface) < distance(second.surface)
            }
            let bedPoint = hit == nil ? viewCamera.bedPoint(at) : nil
            let items = DroppedFiles.Items(providers)
            Task { @MainActor in
                // The documents of another app are readable while the activity holds the drop's permissions.
                // iOS: while the references the app's root makes of them keep their access.
                let documents = await DroppedFiles.load(items).map { documentReference($0).value }
                if documents.isEmpty { return }
                onDropFiles(documents, hit?.copy, hit?.surface, bedPoint)
            }
            return true
        }
    }

    private var exclusion: PlateExclusion {
        var exclusion = state.exclusion
        exclusion.showAll = canvas.collisionVolumes
        return exclusion
    }

    private func cutView(_ mode: CutMode, _ plane: Transform3) -> CutView {
        CutView(
            mesh: mode.mesh,
            instance: mode.instance,
            plane: plane,
            radius: mode.radius,
            contour: mode.described?.contour,
            canCut: mode.canPerform,
            section: mode.described?.section,
            connectors: mode.connectors.enumerated().map { index, connector in
                let described = mode.describedConnectors?.getOrNull(index)
                let sameShape = described.map { $0.type == connector.type && $0.style == connector.style && $0.shape == connector.shape } == true
                return CutConnectorView(
                    position: connector.position,
                    radius: connector.radius,
                    height: connector.height,
                    zAngle: connector.zAngle,
                    mesh: sameShape ? mode.described?.connectorMeshes.getOrNull(index) : nil,
                    dowel: connector.type == .dowel,
                    prism: connector.style == .prism,
                    selected: mode.selectedConnectors.contains(index),
                    invalid: mode.invalidConnectors.contains(index)
                )
            },
            editingConnectors: mode.editingConnectors,
            dovetail: mode.kind == .dovetail,
            groovePlane: mode.describedGroove != nil ? mode.described?.groovePlane : nil,
            grooveAngle: mode.groove.angle,
            previewParts: mode.previewParts,
            drawingLine: mode.drawingLine && !mode.editingConnectors
        )
    }

    /// plateMenu?.let { (position, plate) -> ... }: the menu of the plate a finger
    /// held, or of the empty space off the plates.
    @OrcaMenuBuilder
    private func plateMenuItems(_ position: CGPoint, _ plate: Int?, _ defaultText: String) -> [OrcaMenuElement] {
        // An object of a text or an SVG standing where the finger held the bed.
        let addText = { textActions.add(nil, .part, nil, viewCamera.bedPoint(position), defaultText) }
        let addSvg = {
            svgActions.choose(nil, .part, nil, viewCamera.bedPoint(position))
            svgActions.pickFile()
        }
        if let plate {
            PartPlateContextMenu(
                state: state,
                plate: plate,
                onPaste: onPaste,
                actions: PartPlateMenuActions(
                    selectPlateObjects: plateMenuActions.selectPlateObjects,
                    selectAllPlates: plateMenuActions.selectAllPlates,
                    deletePlateObjects: plateMenuActions.deletePlateObjects,
                    arrangePlate: plateActions.arrange,
                    reloadAll: plateMenuActions.reloadAll,
                    orientPlate: plateActions.orient,
                    deletePlate: plateActions.delete,
                    addPrimitive: plateMenuActions.addPrimitive,
                    addHandyModel: plateMenuActions.addHandyModel,
                    addModels: onAddModel,
                    replaceAllOnPlate: plateMenuActions.replaceAllOnPlate,
                    lockPlate: plateActions.lock,
                    rename: { renamingPlate = $0 },
                    addText: addText,
                    addSvg: addSvg
                ),
                catalog: catalog
            )
        } else {
            PlateContextMenu(
                state: state,
                onAddModel: onAddModel,
                onPaste: onPaste,
                actions: plateMenuActions,
                labels: canvas.labels,
                onAddText: addText,
                onAddSvg: addSvg,
                catalog: catalog
            )
        }
    }

    /// The menus of a copy a finger held: the assembly view's, or the 3D view's.
    @OrcaMenuBuilder
    private func objectMenuItems(_ menu: ObjectMenu) -> [OrcaMenuElement] {
        // Plater::priv::on_right_click() in the assembly view: its own menu.
        if state.assemblyView != nil {
            AssemblyObjectMenu(
                state: state,
                index: menu.index,
                onDelete: onDeleteObject,
                onSetFilament: objectMenuActions.setFilament,
                actions: assemblyViewActions,
                catalog: catalog
            )
        } else {
            ObjectContextMenu(
                state: state,
                menu: menu,
                onSetAutoDrop: onSetAutoDrop,
                onDeleteObject: onDeleteObject,
                actions: objectMenuActions,
                onChooseShape: { type in addingPart = (index: menu.index, type: type, at: menu.position) },
                onAskNumberOfInstances: { askingCopies = menu.index },
                onAskClone: { cloning = menu.index },
                onEditText: { volume in textActions.edit(volume) },
                onEditSvg: { volume in svgActions.edit(volume) },
                onAskRenameVolume: { volume, name in renamingVolume = (volume: volume, name: name) },
                catalog: catalog
            )
        }
    }

    // The canvas runs under the system bars; its controls stay clear of them.
    @ViewBuilder
    private func controls(_ defaultText: String) -> some View {
        // A wide canvas lays its toolbars out as OrcaSlicer's: the main toolbar along the top
        // (GLCanvas3D::_render_main_toolbar()) and the gizmos down the left edge under the sidebar
        // button, as GLGizmosManager stands without BBS_TOOLBAR_ON_TOP, and a gizmo's window at the
        // top beside them, as GLGizmoBase::render_input_window() opens it by the toolbar. A phone
        // has them all in one row.
        let toolColumn = layout.wide && tall && state.assemblyView == nil
        ZStack(alignment: .topLeading) {
            if let texture = state.painting?.texture { uvEditorPane(texture).zIndex(2) }
            // OrcaSlicer's 3D navigator and canvas toolbar (the View menu and the zoom button) of its
            // bottom-left corner; a phone keeps them in the top right corner under the toolbar, as
            // mobile CAD apps place their view cube, clear of the plates, Undo and the slice button.
            // A wide canvas sets the buttons beside the navigator, as OrcaSlicer does
            // (GLCanvas3D::_render_canvas_toolbar() at m_canvas_toolbar_pos), and the preview
            // keeps them in the same corner. The gizmo windows open over them.
            // iOS: one stack that lays the two out either way, so that the navigator's place and
            // the buttons' menu stay as the window grows or shrinks.
            NavigatorStack(row: layout.wide, spacing: 8) {
                if canvas.navigator { PlateNavigator(camera: viewCamera, faceLabels: navigatorFaceLabels(catalog: catalog)) }
                CanvasViewButtons(
                    canvas: canvas,
                    onView: { view in
                        if let view { viewCamera.selectView(view) } else { viewCamera.defaultView() }
                    },
                    onSet: { key, value in
                        onSetCanvas(key, value)
                        // MainFrame's camera menu items run update_ui_from_settings().
                        if key == AppConfigKeys.usePerspectiveCamera { viewCamera.applyFreeCameraCorrection() }
                    },
                    onZoom: { viewCamera.zoomToFit() },
                    assembly: state.assemblyView != nil,
                    section: state.section,
                    sectionActions: sectionActions,
                    xray: state.xray,
                    onToggleXray: onToggleXray
                )
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(controlsSpace)).maxY } action: { navigatorBottom = $0 }
            .padding(.top, CanvasNavigatorTop)
            .padding(.trailing, CanvasMargin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            if toolColumn {
                canvasToolbar(toolColumn, defaultText)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(controlsSpace)).maxY } action: { topControlsBottom = $0 }
                    .padding(.top, 12)
                    .padding(.leading, OrcaSidebarToggleSpace)
                    .padding(.trailing, CanvasMargin)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                // Centred under the sidebar button, and down to the bottom, as the plates and Undo stand beside it.
                OrcaFittedCanvasToolbar(vertical: true) {
                    gizmoTools(defaultText)
                }
                .padding(.leading, (OrcaSidebarToggleSpace - theme.dimensions.minimumTouchTarget) / 2)
                .padding(.top, OrcaSidebarToggleSpace)
                .padding(.bottom, CanvasMargin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            topControls(toolColumn, defaultText)
                // onGloballyPositioned { if (!toolColumn) topControlsBottom = … }: nil while the toolbar above tells it.
                .onGeometryChange(for: CGFloat?.self) { toolColumn ? nil : $0.frame(in: .named(controlsSpace)).maxY } action: { bottom in
                    if let bottom { topControlsBottom = bottom }
                }
                .padding(.top, toolColumn ? CanvasNavigatorTop : 12)
                .padding(.leading, toolColumn ? OrcaSidebarToggleSpace : CanvasMargin)
                .padding(.trailing, CanvasMargin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: toolColumn ? .topLeading : .top)
                // A tool's window stands over the notifications, which its
                // buttons would otherwise lie under on a phone.
                .zIndex(1)
            if state.importing {
                VStack(alignment: .center, spacing: 0) {
                    ProgressView()
                        .controlSize(.large)
                        .tint(theme.colors.accent)
                    Text(PrepareStrings.importingModel)
                        .foregroundStyle(theme.colors.textSide)
                        .font(theme.typography.body14)
                        .padding(.top, 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if state.plate != nil && state.sceneObjects.isEmpty {
                Text(PrepareStrings.emptyPlate)
                    .foregroundStyle(theme.colors.textSide)
                    .font(theme.typography.body14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // The variable layer height bar (LayersEditing::get_bar_rect_screen()):
            // the desktop bar fills the canvas's right edge; here it stands at
            // the right between the controls at the top and those at the bottom.
            if let layerView = state.layerEditing?.view(), !bottomControlsTop.isNaN {
                let top = max(topControlsBottom, navigatorBottom) + CanvasMargin
                let height = bottomControlsTop - CanvasMargin - top
                if height > LayerBarMinHeight {
                    LayerHeightBar(
                        camera: viewCamera,
                        editing: layerView,
                        onPress: layerActions.press,
                        onMove: layerActions.move,
                        onRelease: layerActions.release
                    )
                    .frame(height: height)
                    .padding(.trailing, CanvasMargin)
                    .offset(y: top)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            // The plates and Undo at the bottom left, the notifications and the
            // slice button beside them at the bottom right, never over each other;
            // the assembly view's controls over them (_render_assemble_control()).
            // Beside the gizmos' column of a wide canvas.
            bottomControls
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(controlsSpace)).minY } action: { bottomControlsTop = $0 }
                .padding(EdgeInsets(top: 12, leading: toolColumn ? OrcaSidebarToggleSpace : 12, bottom: 12, trailing: 12))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .coordinateSpace(.named(controlsSpace))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The texture tool's UV editor (Plater's "uv_editor" pane): over the lower
    /// part of the view, or all of it under the toolbar and the sidebar button
    /// ([topControlsBottom]), while it is open on a layer mapped with Unwrap;
    /// the tool's window gives it the room meanwhile.
    @ViewBuilder
    private func uvEditorPane(_ texture: TextureToolMode) -> some View {
        if let editor = texture.uvEditor, texture.unwrapLayer {
            GeometryReader { room in
                TextureUvEditorPane(texture: texture, actions: textureActions.uv)
                    .textureLibrarySheet(slot: texture.picking, library: texture.library, actions: textureActions)
                    .frame(
                        width: room.size.width,
                        height: editor.expanded ? max(room.size.height - topControlsBottom - CanvasMargin, 0) : room.size.height * uvEditorHeight
                    )
                    .frame(width: room.size.width, height: room.size.height, alignment: .bottom)
            }
        }
    }

    /// val gizmoTools: @Composable () -> Unit
    private func gizmoTools(_ defaultText: String) -> GizmoTools {
        GizmoTools(
            state: state,
            onTogglePainting: onTogglePainting,
            onToggleGizmo: onToggleGizmo,
            onToggleCut: cutActions.toggle,
            onToggleText: {
                // GLGizmoEmboss::on_shortcut_key(): on the selected copy, where its volume nearest the view's centre is hit.
                let hit = state.selectedObject.flatMap { viewCamera.surfaceHit($0) }
                textActions.toggle(hit, viewCamera.bedPoint(), defaultText)
            },
            onToggleMeasure: measureActions.toggle,
            onToggleBrimEars: brimEarsActions.toggle,
            onToggleMeshBoolean: meshBooleanActions.toggle,
            onToggleAssembly: assemblyActions.toggle
        )
    }

    /// val canvasToolbar: @Composable (Modifier) -> Unit; the page applies the modifiers where it places it.
    private func canvasToolbar(_ toolColumn: Bool, _ defaultText: String) -> CanvasToolbar {
        CanvasToolbar(
            state: state,
            onAddModel: onAddModel,
            onAddCalibrationCube: onAddCalibrationCube,
            onAddPlate: plateActions.add,
            onAutoOrient: onAutoOrient,
            onAddInstance: onAddInstance,
            onRemoveInstance: onRemoveInstance,
            onSplit: { edit in if let selected = state.selectedObject { objectMenuActions.edit(selected, edit) } },
            onToggleArrange: arrangeActions.toggle,
            onToggleLayerEditing: layerActions.toggle,
            gizmoTools: toolColumn ? nil : gizmoTools(defaultText),
            onOpenAssemblyView: assemblyViewActions.open,
            selectionMode: selectionMode,
            onToggleSelectionMode: { selectionMode.toggle() },
            fitted: toolColumn
        )
    }

    @ViewBuilder
    private func topControls(_ toolColumn: Bool, _ defaultText: String) -> some View {
        VStack(alignment: toolColumn ? .leading : .center, spacing: 8) {
            // The toolbar starts after the sidebar button; the gizmo windows below may use the whole width.
            if !toolColumn {
                Group {
                    if state.assemblyView != nil {
                        AssemblyViewToolbar(
                            state: state,
                            actions: assemblyViewActions,
                            onToggleGizmo: onToggleGizmo,
                            onToggleMeasure: measureActions.toggle,
                            onToggleAssembly: assemblyActions.toggle,
                            onTogglePainting: onTogglePainting
                        )
                    } else {
                        canvasToolbar(toolColumn, defaultText)
                    }
                }
                .padding(.leading, OrcaSidebarToggleSpace - CanvasMargin)
            }
            // _render_paint_toolbar(): the assembly view's filament buttons.
            if state.assemblyView != nil { AssemblyPaintToolbar(state: state, onFill: assemblyViewActions.fillColor) }
            toolWindow
                // CompositionLocalProvider(LocalToolWindowFolds provides toolWindowFolds)
                .environment(\.toolWindowFolds, $toolWindowFolds)
        }
        .onChange(of: state.toolOpen, initial: true) {
            if !state.toolOpen { toolWindowFolds.removeAll() }
        }
    }

    @ViewBuilder
    private var toolWindow: some View {
        let position = state.selectedPosition
        let rotation = state.selectedRotation
        let scale = state.selectedScale
        let size = state.selectedSize
        if let simplify = state.simplify {
            SimplifyPanel(
                plateObject: state.sceneCopies.first { $0.id.mesh == simplify.volume.mesh }?.plateObject,
                mode: simplify,
                actions: simplifyActions
            )
        } else if let cut = state.cut {
            CutPanel(
                mode: cut,
                actions: cutActions,
                imperial: canvas.imperialUnits,
                plateSize: state.plate.map { plate in
                    let area = plate.geometry.printableArea
                    return max(area.map(\.x).max()! - area.map(\.x).min()!, area.map(\.y).max()! - area.map(\.y).min()!)
                } ?? 350.0
            )
        } else if let painting = state.painting, painting.kind == .color {
            PaintingPanel(state: state, painting: painting, actions: paintingActions)
        } else if let painting = state.painting, painting.kind == .supports {
            SupportPaintingPanel(painting: painting, actions: paintingActions)
        } else if let painting = state.painting, painting.kind == .seam {
            SeamPaintingPanel(painting: painting, actions: paintingActions)
        } else if let painting = state.painting, painting.kind == .fuzzySkin {
            FuzzySkinPaintingPanel(painting: painting, actions: paintingActions)
        } else if let painting = state.painting, painting.kind == .textureDisplacement {
            if painting.texture.map({ $0.uvEditor != nil && $0.unwrapLayer }) != true {
                TextureDisplacementPanel(painting: painting, actions: textureActions, paintingActions: paintingActions, camera: { viewCamera.matrices() })
            }
        } else if let text = state.text {
            TextPanel(
                mode: text,
                families: textFamilies,
                actions: textActions,
                imperial: canvas.imperialUnits,
                eye: { viewCamera.eye() },
                modifiersOffered: state.modifiersOffered
            )
        } else if let svg = state.svg {
            SvgPanel(mode: svg, actions: svgActions, imperial: canvas.imperialUnits, eye: { viewCamera.eye() }, modifiersOffered: state.modifiersOffered)
        } else if let measure = state.measure, measure.assembly != nil {
            AssemblyPanel(mode: measure, actions: measureActions, assembly: assemblyActions, imperial: canvas.imperialUnits, inAssemblyView: state.assemblyView != nil)
        } else if let measure = state.measure {
            MeasurePanel(mode: measure, actions: measureActions, imperial: canvas.imperialUnits)
        } else if let meshBoolean = state.meshBoolean {
            MeshBooleanPanel(
                mode: meshBoolean,
                plateObject: state.sceneCopies.first { $0.id == meshBoolean.copy }?.plateObject,
                actions: meshBooleanActions
            )
        } else if let brimEars = state.brimEars {
            BrimEarsPanel(
                mode: brimEars,
                ears: (brimEars.draft ?? state.sceneCopies.first { $0.id == brimEars.copy }?.plateObject.brimPoints ?? []).count,
                actions: brimEarsActions
            )
        } else if let layerEditing = state.layerEditing {
            LayerEditingPanel(mode: layerEditing, actions: layerActions)
        } else if state.arrangeOptionsOpen {
            ArrangeOptionsPanel(settings: state.arrangeSettings, lidar: state.lidar, actions: arrangeActions)
        } else if state.gizmo == .scale, let scale, let size {
            ScaleGizmoPanel(
                state: state,
                scale: scale,
                size: size,
                imperial: canvas.imperialUnits,
                actions: scaleActions,
                onDone: onCloseGizmo,
                onFieldFocus: { onFieldFocus($0, $1, $2) }
            )
        } else if state.gizmo == .move, let position {
            MoveGizmoPanel(
                position: position,
                imperial: canvas.imperialUnits,
                objectCoordinates: state.moveObjectCoordinates,
                canObjectCoordinates: state.canMoveObjectCoordinates,
                // A volume shows its offset in the object; a copy, how far it moves along its own axes.
                relative: state.selectedVolume == nil,
                onCoordinates: onSetMoveObjectCoordinates,
                onSetPosition: onSetPosition,
                onTranslate: onTranslateInObject,
                onDone: onCloseGizmo,
                onFieldFocus: { onFieldFocus($0, $1, $2) }
            )
        } else if state.gizmo == .rotate, let rotation {
            RotateGizmoPanel(state: state, rotation: rotation, actions: rotationActions, onDone: onCloseGizmo, onFieldFocus: { onFieldFocus($0, $1, $2) })
        }
    }

    private var bottomControls: some View {
        VStack(alignment: .center, spacing: 8) {
            if let mode = state.assemblyView {
                AssemblyViewPanel(mode: mode, selection: assemblySelection, actions: assemblyViewActions, painting: state.painting?.kind == .color)
            }
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    // The plates' numbers and icons, under the thumb once there are several; the assembly view has no plates.
                    if state.plateOrigins.count > 1 && state.assemblyView == nil {
                        PlateStrip(
                            count: state.plateOrigins.count,
                            current: state.currentPlate,
                            onSelect: plateActions.select,
                            enabled: state.canEditPlate,
                            locked: state.lockedPlates,
                            actions: { index in
                                // PartPlate's icons (Plater::select_plate_by_hover_id).
                                PlateMenuItems(
                                    actions: PlateIconActions(
                                        delete: { plateActions.delete(index) },
                                        orient: { plateActions.orient(index) },
                                        arrange: { plateActions.arrange(index) },
                                        lock: { plateActions.lock(index) },
                                        settings: {
                                            plateActions.select(index)
                                            customizingPlate = index
                                        },
                                        moveToFront: { plateActions.moveToFront(index) },
                                        rename: { renamingPlate = index }
                                    ),
                                    enabled: state.canEditPlate,
                                    locked: state.lockedPlates.contains(index),
                                    deletable: state.canDeletePlate,
                                    first: index == 0,
                                    customized: state.customizedPlates.contains(index),
                                    catalog: catalog
                                ).elements
                            }
                        )
                    }
                    HStack(alignment: .center, spacing: 8) {
                        // BBLTopbar's Undo and Redo, which a phone keeps under the thumb over the plate.
                        OrcaCanvasToolbar {
                            OrcaCanvasTool(.topbarUndo, contentDescription: catalog.translate("Undo"), onClick: onUndo, enabled: state.canUndo)
                            OrcaCanvasTool(.topbarRedo, contentDescription: catalog.translate("Redo"), onClick: onRedo, enabled: state.canRedo)
                        }
                        // PartPlate's IDEX/IQEX mode icon of the current plate, while the printer is
                        // one (is_imex): it shows the mode the plate prints in, which its icon follows.
                        if !state.imexModes.isEmpty && state.assemblyView == nil {
                            let effective = state.plateImexModes.getOrNull(state.currentPlate) ?? Imex.primary
                            OrcaCanvasToolbar {
                                ImexModeTool(
                                    kind: state.imexModes.first { $0.name == effective }?.kind ?? .primary,
                                    mode: state.plateImexMode,
                                    conflict: state.imexConflict,
                                    enabled: state.canEditPlate,
                                    onCycle: { plateActions.cycleImexMode(state.currentPlate) }
                                )
                            }
                            // iOS: SwiftUI gave the icon of a toolbar that comes with its printer the
                            // frame of the whole page, which VoiceOver touches the middle of.
                            .accessibilityElement(children: .contain)
                        }
                    }
                }
                // Measured before the notifications, as a Row measures what has no weight first.
                .layoutPriority(1)
                VStack(alignment: .trailing, spacing: 8) {
                    // GLCanvas3D::_render() renders no notifications over the assembly view.
                    if state.assemblyView == nil {
                        Notifications(
                            state: state,
                            imperial: canvas.imperialUnits,
                            onCancelSlicing: onCancelSlicing,
                            onDismissProblem: onDismissProblem,
                            onRepairObject: onRepairObject,
                            onJumpTo: onJumpTo,
                            actions: notificationActions,
                            showHints: canvas.showHints,
                            onShowHints: { onSetCanvas(AppConfigKeys.showHints, String($0)) }
                        )
                    }
                    // In a wide window the slice button sits in the tab bar, as on desktop.
                    if layout == .compact {
                        SliceButton(mode: state.sliceMode, enabled: state.sliceEnabled, onSlice: onSlice, onModeChange: onSliceModeChange)
                    }
                }
                // The notifications take the width the plates and Undo leave.
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// The type of the documents "Export as one STL/DRC" writes: any file, so the
/// document provider keeps the extension the suggested name has.
private let meshMimeType = "application/octet-stream"

/// FT_SVG of the desktop app's file dialogs.
private let zipMimeType = "application/zip"

private let svgMimeType = "image/svg+xml"

/// iOS: the coordinate space of the page's controls, in which they measure each other (boundsInParent()).
private let controlsSpace = "PrepareControls"

/// The context menu asked for over the object [index], at [position] in the plate view.
private struct ObjectMenu: Equatable {
    var index: Int
    var position: CGPoint
}

/// What the object menu of the 3D view does to the copy at an index of the scene.
final class PrepareObjectMenuActions: @unchecked Sendable {
    let addInstance: (_ index: Int) -> Void
    let removeInstance: (_ index: Int) -> Void
    let setNumberOfInstances: (_ index: Int, _ number: Int) -> Void
    let manipulate: (_ index: Int, Manipulation) -> Void
    let addPart: (_ index: Int, _ shape: String, _ type: VolumeType, _ name: String) -> Void
    let addHeightRange: (_ index: Int) -> Void
    let edit: (_ index: Int, ObjectEdit) -> Void
    let fillBed: (_ index: Int) -> Void
    let setAsIndividual: (_ index: Int) -> Void
    let clone: (_ index: Int, _ count: Int, _ arrange: Bool) -> Void
    let cut: (_ index: Int) -> Void
    let copy: (_ index: Int) -> Void
    let paste: (_ index: Int) -> Void
    /// "Simplify Model": the gizmo opens on the object.
    let simplify: (_ index: Int) -> Void
    let setPrintable: (_ index: Int, Bool) -> Void
    let setFilament: (_ index: Int, _ filament: Int) -> Void
    let toggleFlushOption: (_ index: Int, FlushOption) -> Void
    let editProcessSettings: (_ index: Int) -> Void
    let copyProcessSettings: (_ index: Int) -> Void
    let pasteProcessSettings: (_ index: Int) -> Void
    /// Opens the document picker for the object's new mesh.
    let replace: (_ index: Int) -> Void
    /// Opens the folder picker whose files replace the object's volumes.
    let replaceAll: (_ index: Int) -> Void
    /// Opens where the object is written, suggesting a file named after it.
    let export: (_ index: Int, MeshFormat, _ name: String) -> Void
    /// "Invalidate cut info" of a part of a cut.
    let invalidateCutInfo: (_ index: Int) -> Void
    /// "Load..." of the submenus that add a part: opens the file picker for the volumes.
    let loadPart: (_ index: Int, _ type: VolumeType) -> Void
    /// Plater::reload_from_disk() of the object's volumes.
    let reloadFromDisk: (_ index: Int) -> Void
    /// The multi-selection menu's items over the selected objects.
    let selection: SelectionMenuActions?
    /// The part menu's items over the volume the canvas selected alone.
    let part: PreparePartMenuActions?
    /// The menu of several volumes of one object over the copy at the index of the scene, which the canvas picked them on.
    let volumes: ((_ index: Int) -> VolumesMenuActions)?
    /// "Edit in Parameter Table" of the object and the part menus: the table opens on the item's row, or on none.
    let openParameterTable: (SettingsItem?) -> Void

    init(
        addInstance: @escaping (_ index: Int) -> Void,
        removeInstance: @escaping (_ index: Int) -> Void,
        setNumberOfInstances: @escaping (_ index: Int, _ number: Int) -> Void,
        manipulate: @escaping (_ index: Int, Manipulation) -> Void,
        addPart: @escaping (_ index: Int, _ shape: String, _ type: VolumeType, _ name: String) -> Void,
        addHeightRange: @escaping (_ index: Int) -> Void,
        edit: @escaping (_ index: Int, ObjectEdit) -> Void,
        fillBed: @escaping (_ index: Int) -> Void,
        setAsIndividual: @escaping (_ index: Int) -> Void,
        clone: @escaping (_ index: Int, _ count: Int, _ arrange: Bool) -> Void,
        cut: @escaping (_ index: Int) -> Void,
        copy: @escaping (_ index: Int) -> Void,
        paste: @escaping (_ index: Int) -> Void,
        simplify: @escaping (_ index: Int) -> Void,
        setPrintable: @escaping (_ index: Int, Bool) -> Void,
        setFilament: @escaping (_ index: Int, _ filament: Int) -> Void,
        toggleFlushOption: @escaping (_ index: Int, FlushOption) -> Void,
        editProcessSettings: @escaping (_ index: Int) -> Void,
        copyProcessSettings: @escaping (_ index: Int) -> Void,
        pasteProcessSettings: @escaping (_ index: Int) -> Void,
        replace: @escaping (_ index: Int) -> Void,
        replaceAll: @escaping (_ index: Int) -> Void,
        export: @escaping (_ index: Int, MeshFormat, _ name: String) -> Void,
        invalidateCutInfo: @escaping (_ index: Int) -> Void = { _ in },
        loadPart: @escaping (_ index: Int, _ type: VolumeType) -> Void = { _, _ in },
        reloadFromDisk: @escaping (_ index: Int) -> Void = { _ in },
        selection: SelectionMenuActions? = nil,
        part: PreparePartMenuActions? = nil,
        volumes: ((_ index: Int) -> VolumesMenuActions)? = nil,
        openParameterTable: @escaping (SettingsItem?) -> Void = { _ in }
    ) {
        self.addInstance = addInstance
        self.removeInstance = removeInstance
        self.setNumberOfInstances = setNumberOfInstances
        self.manipulate = manipulate
        self.addPart = addPart
        self.addHeightRange = addHeightRange
        self.edit = edit
        self.fillBed = fillBed
        self.setAsIndividual = setAsIndividual
        self.clone = clone
        self.cut = cut
        self.copy = copy
        self.paste = paste
        self.simplify = simplify
        self.setPrintable = setPrintable
        self.setFilament = setFilament
        self.toggleFlushOption = toggleFlushOption
        self.editProcessSettings = editProcessSettings
        self.copyProcessSettings = copyProcessSettings
        self.pasteProcessSettings = pasteProcessSettings
        self.replace = replace
        self.replaceAll = replaceAll
        self.export = export
        self.invalidateCutInfo = invalidateCutInfo
        self.loadPart = loadPart
        self.reloadFromDisk = reloadFromDisk
        self.selection = selection
        self.part = part
        self.volumes = volumes
        self.openParameterTable = openParameterTable
    }

    static let none = PrepareObjectMenuActions(
        addInstance: { _ in }, removeInstance: { _ in }, setNumberOfInstances: { _, _ in }, manipulate: { _, _ in },
        addPart: { _, _, _, _ in }, addHeightRange: { _ in }, edit: { _, _ in }, fillBed: { _ in }, setAsIndividual: { _ in },
        clone: { _, _, _ in }, cut: { _ in }, copy: { _ in }, paste: { _ in }, simplify: { _ in },
        setPrintable: { _, _ in }, setFilament: { _, _ in }, toggleFlushOption: { _, _ in }, editProcessSettings: { _ in },
        copyProcessSettings: { _ in }, pasteProcessSettings: { _ in }, replace: { _ in }, replaceAll: { _ in }, export: { _, _, _ in }
    )
}

/// What the part menu of the 3D view does to a volume selected alone
/// (Selection::Volume): by the volume itself, or by its index in the object
/// over the copy at an index of the scene, which the canvas picked it on.
final class PreparePartMenuActions: @unchecked Sendable {
    /// ObjectList::rename_item() of the volume.
    let rename: (ObjectPartId, _ name: String) -> Void
    /// Cut, or Copy, of the volume over the copy.
    let copy: (_ index: Int, _ volume: Int, _ cut: Bool) -> Void
    let delete: (ObjectPartId) -> Void
    /// The commands that change the volume's mesh.
    let edit: (ObjectPartId, ObjectEdit) -> Void
    /// "Simplify Model": the gizmo opens on the volume.
    let simplify: (_ index: Int, _ volume: Int) -> Void
    /// Center, Drop and Mirror of the volume in the world, by its box over the copy.
    let center: (_ index: Int, _ volume: Int) -> Void
    let drop: (_ index: Int, _ volume: Int) -> Void
    let mirror: (_ index: Int, _ volume: Int, CoreModel.Axis) -> Void
    let editProcessSettings: (_ index: Int, _ volume: Int) -> Void
    let copyProcessSettings: (ObjectPartId) -> Void
    let pasteProcessSettings: (ObjectPartId) -> Void
    let changeType: (ObjectPartId, VolumeType) -> Void
    /// "Precise Seam Type" of a Precise Seam modifier: the subtype as picked.
    let setPreciseSeamType: (ObjectPartId, VolumeType) -> Void
    let reloadFromDisk: (ObjectPartId) -> Void
    /// Opens the document picker for the volume's new mesh.
    let replace: (_ index: Int, _ volume: Int) -> Void
    /// "Change Filament", 0 for the object's.
    let setFilament: (ObjectPartId, _ filament: Int) -> Void

    init(
        rename: @escaping (ObjectPartId, _ name: String) -> Void,
        copy: @escaping (_ index: Int, _ volume: Int, _ cut: Bool) -> Void,
        delete: @escaping (ObjectPartId) -> Void,
        edit: @escaping (ObjectPartId, ObjectEdit) -> Void,
        simplify: @escaping (_ index: Int, _ volume: Int) -> Void,
        center: @escaping (_ index: Int, _ volume: Int) -> Void,
        drop: @escaping (_ index: Int, _ volume: Int) -> Void,
        mirror: @escaping (_ index: Int, _ volume: Int, CoreModel.Axis) -> Void,
        editProcessSettings: @escaping (_ index: Int, _ volume: Int) -> Void,
        copyProcessSettings: @escaping (ObjectPartId) -> Void,
        pasteProcessSettings: @escaping (ObjectPartId) -> Void,
        changeType: @escaping (ObjectPartId, VolumeType) -> Void,
        setPreciseSeamType: @escaping (ObjectPartId, VolumeType) -> Void,
        reloadFromDisk: @escaping (ObjectPartId) -> Void,
        replace: @escaping (_ index: Int, _ volume: Int) -> Void,
        setFilament: @escaping (ObjectPartId, _ filament: Int) -> Void
    ) {
        self.rename = rename
        self.copy = copy
        self.delete = delete
        self.edit = edit
        self.simplify = simplify
        self.center = center
        self.drop = drop
        self.mirror = mirror
        self.editProcessSettings = editProcessSettings
        self.copyProcessSettings = copyProcessSettings
        self.pasteProcessSettings = pasteProcessSettings
        self.changeType = changeType
        self.setPreciseSeamType = setPreciseSeamType
        self.reloadFromDisk = reloadFromDisk
        self.replace = replace
        self.setFilament = setFilament
    }
}

/// What the plates of the 3D view do: selected, added after the last one, and what their icons do.
final class PlateActions: @unchecked Sendable {
    let select: (_ index: Int) -> Void
    let add: () -> Void
    let delete: (_ index: Int) -> Void
    let lock: (_ index: Int) -> Void
    let rename: (_ index: Int, _ name: String) -> Void
    let moveToFront: (_ index: Int) -> Void
    let orient: (_ index: Int) -> Void
    let arrange: (_ index: Int) -> Void
    /// PlateSettingsDialog's OK for the current plate, and whether the user agreed to what spiral vase mode needs.
    let settings: (PlateSettingsChoice, _ vaseSettingsAgreed: Bool) -> Void
    /// PlateSettingsDialog closed without OK.
    let cancelSettings: () -> Void
    /// The current plate's IDEX/IQEX mode set (PartPlate::set_imex_mode()).
    let imexMode: (String) -> Void
    /// A tap on the IDEX/IQEX mode icon of the plate at an index: its next mode.
    let cycleImexMode: (_ index: Int) -> Void
    /// IMEXFilamentPickerPopover's choice: the current plate's physical head prints the filament slot (from 1).
    let imexHeadFilament: (_ head: Int, _ slot: Int) -> Void

    init(
        select: @escaping (_ index: Int) -> Void,
        add: @escaping () -> Void,
        delete: @escaping (_ index: Int) -> Void,
        lock: @escaping (_ index: Int) -> Void,
        rename: @escaping (_ index: Int, _ name: String) -> Void,
        moveToFront: @escaping (_ index: Int) -> Void,
        orient: @escaping (_ index: Int) -> Void,
        arrange: @escaping (_ index: Int) -> Void,
        settings: @escaping (PlateSettingsChoice, _ vaseSettingsAgreed: Bool) -> Void,
        cancelSettings: @escaping () -> Void,
        imexMode: @escaping (String) -> Void = { _ in },
        cycleImexMode: @escaping (_ index: Int) -> Void = { _ in },
        imexHeadFilament: @escaping (_ head: Int, _ slot: Int) -> Void = { _, _ in }
    ) {
        self.select = select
        self.add = add
        self.delete = delete
        self.lock = lock
        self.rename = rename
        self.moveToFront = moveToFront
        self.orient = orient
        self.arrange = arrange
        self.settings = settings
        self.cancelSettings = cancelSettings
        self.imexMode = imexMode
        self.cycleImexMode = cycleImexMode
        self.imexHeadFilament = imexHeadFilament
    }

    static let none = PlateActions(
        select: { _ in }, add: {}, delete: { _ in }, lock: { _ in }, rename: { _, _ in }, moveToFront: { _ in }, orient: { _ in },
        arrange: { _ in }, settings: { _, _ in }, cancelSettings: {}
    )
}

/// What the canvas menu over empty space adds (MenuFactory::create_default_menu).
final class PlateMenuActions: @unchecked Sendable {
    /// ObjectList::load_shape_object(): a shape of create_mesh() with its translated name.
    let addPrimitive: (_ shape: String, _ name: String) -> Void
    let addHandyModel: (HandyModel) -> Void
    /// Plater::show_view3D_labels(), which keeps show_labels.
    let showLabels: (Bool) -> Void
    /// The Edit menu's "Delete all" and "Duplicate Current Plate", which a phone offers over the plate.
    let deleteAll: () -> Void
    let duplicatePlate: () -> Void
    /// The File menu's Import > "Import Zip Archive", which a phone offers with the other ways to add models.
    let importZip: () -> Void
    /// The items of a plate's menu (MenuFactory::plate_menu()) that act on the current plate, and its "Replace all with 3D files".
    let selectPlateObjects: () -> Void
    let selectAllPlates: () -> Void
    let deletePlateObjects: () -> Void
    let reloadAll: () -> Void
    let replaceAllOnPlate: (Int) -> Void

    init(
        addPrimitive: @escaping (_ shape: String, _ name: String) -> Void,
        addHandyModel: @escaping (HandyModel) -> Void,
        showLabels: @escaping (Bool) -> Void,
        deleteAll: @escaping () -> Void = {},
        duplicatePlate: @escaping () -> Void = {},
        importZip: @escaping () -> Void = {},
        selectPlateObjects: @escaping () -> Void = {},
        selectAllPlates: @escaping () -> Void = {},
        deletePlateObjects: @escaping () -> Void = {},
        reloadAll: @escaping () -> Void = {},
        replaceAllOnPlate: @escaping (Int) -> Void = { _ in }
    ) {
        self.addPrimitive = addPrimitive
        self.addHandyModel = addHandyModel
        self.showLabels = showLabels
        self.deleteAll = deleteAll
        self.duplicatePlate = duplicatePlate
        self.importZip = importZip
        self.selectPlateObjects = selectPlateObjects
        self.selectAllPlates = selectAllPlates
        self.deletePlateObjects = deletePlateObjects
        self.reloadAll = reloadAll
        self.replaceAllOnPlate = replaceAllOnPlate
    }

    static let none = PlateMenuActions(addPrimitive: { _, _ in }, addHandyModel: { _ in }, showLabels: { _ in })
}

/// MenuFactory::default_menu(), which the canvas opens over empty space:
/// Add Primitive, Add Handy models and Add Models, then Show Labels, checked
/// while the 3D view shows the objects' names ([labels]). Paste stands first,
/// as a phone offers it where a finger is held, for the Edit menu's Paste.
///
/// iOS: the menu's items, which the screen opens with
/// orcaContextMenu(expanded:position:onDismissRequest:) on the 3D view where
/// the finger held it; iOS closes the menu itself.
private struct PlateContextMenu: OrcaMenuComponent {
    let state: PrepareUiState
    let onAddModel: () -> Void
    let onPaste: () -> Void
    let actions: PlateMenuActions
    let labels: Bool
    var onAddText: () -> Void = {}
    var onAddSvg: () -> Void = {}
    let catalog: OrcaCatalog

    @OrcaMenuBuilder var elements: [OrcaMenuElement] {
        OrcaMenuItem(catalog.translate("Paste"), onClick: onPaste, enabled: state.canPasteOnPlate)
        // MainFrame::can_delete_all(): objects on the plates.
        OrcaMenuItem(catalog.translate("Delete All"), onClick: actions.deleteAll, enabled: state.canEditPlate && !state.sceneCopies.isEmpty)
        OrcaMenuItem(catalog.translate("Duplicate Current Plate"), onClick: actions.duplicatePlate, enabled: state.canAddPlate)
        OrcaMenuSeparator()
        AddObjectItems(
            enabled: state.canEditPlate,
            addPrimitive: actions.addPrimitive,
            addHandyModel: actions.addHandyModel,
            addModels: onAddModel,
            addText: onAddText,
            addSvg: onAddSvg,
            catalog: catalog
        )
        OrcaMenuItem(catalog.translate("Import ZIP Archive") + "...", onClick: actions.importZip, enabled: state.canEditPlate)
        OrcaMenuSeparator()
        // Plater::is_view3D_shown(): the assembly view has no labels.
        let shown = state.assemblyView == nil
        OrcaMenuCheckItem(catalog.translate("Show Labels"), checked: labels && shown, onClick: { actions.showLabels(!labels) }, enabled: shown)
    }
}

/// on_plate_right_click(): the menu of the plate a finger held on, which became
/// the current plate first (MenuFactory::plate_menu()), as the object list's
/// plate item opens it. Paste stands first, as in the menu over empty space.
///
/// iOS: the menu's items, as PlateContextMenu's.
private struct PartPlateContextMenu: OrcaMenuComponent {
    let state: PrepareUiState
    let plate: Int
    let onPaste: () -> Void
    let actions: PartPlateMenuActions
    let catalog: OrcaCatalog

    @OrcaMenuBuilder var elements: [OrcaMenuElement] {
        OrcaMenuItem(catalog.translate("Paste"), onClick: onPaste, enabled: state.canPasteOnPlate)
        OrcaMenuSeparator()
        let current = state.canEditPlate && plate == state.currentPlate
        PartPlateMenuItems(
            state: PartPlateMenuState(
                index: plate,
                current: current,
                occupied: current && !state.currentPlateCopies.isEmpty,
                locked: state.lockedPlates.contains(plate),
                deletable: state.canDeletePlate,
                anyObjects: !state.sceneObjects.isEmpty,
                enabled: state.canEditPlate
            ),
            actions: actions,
            catalog: catalog
        )
    }
}

/// The object menu the canvas opens over a copy (Plater::priv::on_right_click, MenuFactory::object_menu).
///
/// iOS: the menu's items, as PlateContextMenu's; none once the copy is gone.
private struct ObjectContextMenu: OrcaMenuComponent {
    let state: PrepareUiState
    let menu: ObjectMenu
    let onSetAutoDrop: (_ index: Int, _ enabled: Bool) -> Void
    let onDeleteObject: (_ index: Int) -> Void
    let actions: PrepareObjectMenuActions
    let onChooseShape: (VolumeType) -> Void
    let onAskNumberOfInstances: () -> Void
    let onAskClone: () -> Void
    var onEditText: (ObjectPartId) -> Void = { _ in }
    var onEditSvg: (ObjectPartId) -> Void = { _ in }
    /// The part menu's Rename: the canvas asks for the volume's name.
    var onAskRenameVolume: (ObjectPartId, _ name: String) -> Void = { _, _ in }
    let catalog: OrcaCatalog

    @OrcaMenuBuilder var elements: [OrcaMenuElement] {
        if let copy = state.sceneCopies.getOrNull(menu.index) {
            items(copy)
        }
    }

    @MainActor @OrcaMenuBuilder
    private func items(_ copy: SceneCopy) -> [OrcaMenuElement] {
        let index = menu.index
        let filaments = zip(state.filamentNames, state.filamentColors).map { filament, color in
            MenuFilament(name: filament, color: rgbaColor(color))
        }
        // Plater::priv::on_right_click() over a copy of a selection of several objects.
        let selection = actions.selection
        let selectionMenu = state.selectionMenu
        if let selection, let selectionMenu, state.selectedObjects.contains(index) {
            SelectionMenuItems(
                state: selectionMenu.withFilaments(filaments.count > 1 ? filaments : []),
                actions: selection,
                onClone: onAskClone,
                catalog: catalog
            )
        } else {
            // Plater::priv::on_right_click() over the copy whose volumes are selected together
            // (Selection::is_multiple_volume()): multi_selection_menu()'s branch of several volumes.
            let volumes = actions.volumes
            let group = state.volumeGroup
            if let volumes, group.count > 1, index == state.selectedObject, group.first?.mesh == copy.id.mesh {
                VolumesMenuItems(
                    state: volumesMenuState(
                        copy.plateObject,
                        group.map(\.index),
                        state.canEditPlate,
                        filaments: filaments.count > 1 ? filaments : [],
                        settingsClipboard: state.settingsClipboard
                    ),
                    actions: volumes(index),
                    catalog: catalog
                )
            } else {
                partOrObjectItems(copy, index, filaments)
            }
        }
    }

    @MainActor @OrcaMenuBuilder
    private func partOrObjectItems(_ copy: SceneCopy, _ index: Int, _ filaments: [MenuFilament]) -> [OrcaMenuElement] {
        // Plater::priv::on_right_click() over the copy whose volume is selected alone
        // (Selection::is_single_volume() or is_single_modifier()): MenuFactory::part_menu(),
        // or text_part_menu() and svg_part_menu() of a volume embossed from a text or an SVG.
        let part = actions.part
        let volume = state.selectedVolume.flatMap { selected in index == state.selectedObject && selected.id.mesh == copy.id.mesh ? selected.id : nil }
        let partMenu = volume.flatMap {
            partMenuState(
                copy.plateObject,
                $0.index,
                copy.instance,
                state.canEditPlate,
                clipboard: state.clipboard,
                simplifying: state.simplify != nil,
                filaments: filaments,
                settingsClipboard: state.settingsClipboard
            )
        }
        if let part, let volume, let partMenu {
            let at = volume.index
            let volumeName = copy.plateObject.volumeName(at: at, catalog: catalog)
            PartMenuItems(
                state: partMenu,
                actions: PartMenuActions(
                    rename: { onAskRenameVolume(volume, volumeName) },
                    // The Edit menu for the volume over the copy the canvas picked it on.
                    cut: { part.copy(index, at, true) },
                    copy: { part.copy(index, at, false) },
                    paste: { actions.paste(index) },
                    editText: { onEditText(volume) },
                    editSvg: { onEditSvg(volume) },
                    delete: { part.delete(volume) },
                    edit: { part.edit(volume, $0) },
                    simplify: { part.simplify(index, at) },
                    center: { part.center(index, at) },
                    drop: { part.drop(index, at) },
                    mirror: { part.mirror(index, at, $0) },
                    editProcessSettings: { part.editProcessSettings(index, at) },
                    copyProcessSettings: { part.copyProcessSettings(volume) },
                    pasteProcessSettings: { part.pasteProcessSettings(volume) },
                    changeType: { part.changeType(volume, $0) },
                    setPreciseSeamType: { part.setPreciseSeamType(volume, $0) },
                    reloadFromDisk: { part.reloadFromDisk(volume) },
                    replace: { part.replace(index, at) },
                    setFilament: { part.setFilament(volume, $0) },
                    editInParameterTable: { actions.openParameterTable(.volume(SettingsItem.Volume(id: volume))) }
                ),
                catalog: catalog
            )
        } else {
            objectItems(copy, index, filaments)
        }
    }

    @MainActor @OrcaMenuBuilder
    private func objectItems(_ copy: SceneCopy, _ index: Int, _ filaments: [MenuFilament]) -> [OrcaMenuElement] {
        let name = copy.plateObject.displayName()
        // append_menu_item_edit_text(): an object made of a text alone.
        let ownVolume = ObjectPartId(mesh: copy.id.mesh, index: 0)
        let editText: (() -> Void)? = copy.plateObject.parts.isEmpty && copy.plateObject.volume.emboss?.kind == .text
            ? { onEditText(ownVolume) }
            : nil
        // append_menu_item_edit_svg(): an object made of an SVG alone.
        let editSvg: (() -> Void)? = copy.plateObject.parts.isEmpty && copy.plateObject.volume.emboss?.kind == .svg
            ? { onEditSvg(ownVolume) }
            : nil
        ObjectMenuItems(
            state: objectMenuState(
                copy.plateObject,
                copy.instance,
                state.plate,
                state.canEditPlate,
                clipboard: state.clipboard,
                simplifying: state.simplify != nil,
                filaments: filaments,
                flushing: state.flushing,
                settingsClipboard: state.settingsClipboard,
                listClipboard: state.listClipboard
            ),
            actions: ObjectMenuActions(
                cut: { actions.cut(index) },
                copy: { actions.copy(index) },
                paste: { actions.paste(index) },
                addInstance: { actions.addInstance(index) },
                removeInstance: { actions.removeInstance(index) },
                setNumberOfInstances: onAskNumberOfInstances,
                fillBedWithInstances: { actions.fillBed(index) },
                setAsIndividual: { actions.setAsIndividual(index) },
                clone: onAskClone,
                center: { actions.manipulate(index, .center) },
                drop: { actions.manipulate(index, .drop) },
                mirror: { actions.manipulate(index, .mirror(Manipulation.Mirror(axis: $0))) },
                delete: { onDeleteObject(index) },
                addPart: onChooseShape,
                addHeightRange: { actions.addHeightRange(index) },
                setAutoDrop: { onSetAutoDrop(index, $0) },
                edit: { actions.edit(index, $0) },
                simplify: { actions.simplify(index) },
                setPrintable: { actions.setPrintable(index, $0) },
                setFilament: { actions.setFilament(index, $0) },
                toggleFlushOption: { actions.toggleFlushOption(index, $0) },
                editProcessSettings: { actions.editProcessSettings(index) },
                copyProcessSettings: { actions.copyProcessSettings(index) },
                pasteProcessSettings: { actions.pasteProcessSettings(index) },
                reloadFromDisk: { actions.reloadFromDisk(index) },
                replace: { actions.replace(index) },
                replaceAll: { actions.replaceAll(index) },
                export: { format in actions.export(index, format, name) },
                invalidateCutInfo: { actions.invalidateCutInfo(index) },
                editText: editText,
                editSvg: editSvg,
                // Plater::PopupObjectTableBySelection() of the object list's selection: the object's
                // row, which a copy of several selected alone leaves to none (its instance item).
                editInParameterTable: {
                    actions.openParameterTable(copy.plateObject.instances.count == 1 ? .object(SettingsItem.Object(mesh: copy.id.mesh)) : nil)
                }
            ),
            catalog: catalog
        )
    }
}

/// Notifications of the canvas: problems, progress, the object info.
///
/// iOS: its notifications stand in the column of its caller, each a child of
/// it, as the composable's do.
private struct Notifications: View {
    let state: PrepareUiState
    let imperial: Bool
    let onCancelSlicing: () -> Void
    let onDismissProblem: () -> Void
    let onRepairObject: () -> Void
    let onJumpTo: (ValidationNotice) -> Void
    var actions: NotificationActions = NotificationActions.none
    /// show_hints: whether the daily tips under the slicing progress are expanded, and its keeping.
    var showHints: Bool = false
    var onShowHints: (Bool) -> Void = { _ in }
    // remember(name) of the unknown font's notification, and remember { } of the
    // filaments' limit, which their notifications forget as they leave.
    @State private var unknownFontClosed = Remembered(false)
    @State private var extrudersLimitClosed = Remembered(false)
    @State private var redraws = 0
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let _ = redraws
        // update_background_process() pushes the validation's messages again after
        // every change of the plate, and reload_scene() the clash: a closed one
        // shows again once the objects change.
        ForEach(Array(state.validationWarnings.enumerated()), id: \.offset) { _, notice in
            ValidationNotification(
                level: .warning,
                title: catalog.translate("WARNING:"),
                text: notice.text,
                objectName: notice.targetObject?.displayName(),
                option: notice.option,
                pushed: AnyHashable(state.sceneObjects)
            ) { onJumpTo(notice) }
        }
        if let notice = state.validationError {
            ValidationNotification(
                level: .error,
                title: catalog.translate("Error:"),
                text: notice.text,
                objectName: notice.targetObject?.displayName(),
                option: notice.option,
                pushed: AnyHashable(state.sceneObjects)
            ) { onJumpTo(notice) }
        }
        if !state.clashedObjects.isEmpty {
            ObjectClashedNotification(names: state.clashedObjects.map { $0.displayName() }, pushed: AnyHashable(state.sceneObjects))
        }
        // Plater::priv::on_slicing_update() and GLCanvas3D::_update_slice_error_status()
        // of the current plate's G-code.
        ForEach(state.sliceNotices.indices, id: \.self) { index in
            let view = state.sliceNotices[index]
            SliceNoticeNotification(notice: view.notice, objectName: view.jump?.targetObject?.displayName(), onJumpTo: { if let jump = view.jump { onJumpTo(jump) } })
        }
        if state.postProcessSkipped { PostProcessSkippedNotification() }
        // GLCanvas3D::reload_scene(): the plate's tower and filaments, as the 3D
        // editor's warnings (push_plater_warning_notification() and the
        // customized ones, "Warning:" above the text).
        if state.primeTowerOutside { PlaterWarningNotification(text: catalog.translate("The prime tower extends beyond the plate boundary.")) }
        if state.somethingNotShown { PlaterWarningNotification(text: catalog.translate("Only the object being edited is visible.")) }
        let unknownFont = state.text.flatMap { $0.unknownFont && !$0.busy ? $0 : nil }
        let fontName = unknownFont.map { $0.style.faceName.ifEmpty($0.style.fontPath) }
        let fontClosed = unknownFontClosed.value([fontName])
        if let name = fontName, !fontClosed {
            UnknownFontNotification(name: name) {
                unknownFontClosed.set(true, [name])
                redraws += 1
            }
        }
        if state.seqPrintInfo { SeqPrintInfoNotification(onClose: actions.closeSeqPrintInfo) }
        if let name = state.exportFinished { ExportFinishedNotification(name: name, onClose: actions.closeExportFinished) }
        ForEach(state.noticeNotifications.indices, id: \.self) { index in
            let notice = state.noticeNotifications[index]
            NoticeNotification(notice: notice, onClose: { actions.closeNotice(notice) })
        }
        ForEach(state.simplifySuggestions.indices, id: \.self) { index in
            let target = state.simplifySuggestions[index]
            SimplifySuggestionNotification(
                name: target.displayName(),
                onSimplify: { actions.simplify(target.mesh) },
                onClose: { actions.closeSimplifySuggestion(target.mesh) }
            )
        }
        if state.profileUpdates?.notified == true {
            ProfileUpdateAvailableNotification(onDetail: { actions.profileUpdates(true) }, onClose: { actions.profileUpdates(false) })
        }
        ForEach(state.profileUpdatesInstalled.indices, id: \.self) { index in
            let update = state.profileUpdatesInstalled[index]
            ProfileUpdateFinishedNotification(vendor: update.vendor, version: update.version, onClose: { actions.closeProfileUpdateInstalled(update) })
        }
        // GLGizmoMmuSegmentation::on_opening(): show_notification_extruders_limit_exceeded().
        let extrudersLimit = state.painting?.kind == .color && state.filamentColors.count > mmuExtrudersLimit
        let limitClosed = extrudersLimitClosed.value([extrudersLimit])
        if extrudersLimit && !limitClosed {
            OrcaNotification(onClose: {
                extrudersLimitClosed.set(true, [true])
                redraws += 1
            }) {
                OrcaNotificationText(
                    catalog.format(
                        OrcaText(
                            msgid: "Filament count exceeds the maximum number that painting tool supports. Only the first %1% filament will be available in painting tool.",
                            args: [String(mmuExtrudersLimit)],
                            msgidPlural: "Filament count exceeds the maximum number that painting tool supports. Only the first %1% filaments will be available in painting tool.",
                            count: Int64(mmuExtrudersLimit)
                        )
                    )
                )
            }
        }
        ForEach(state.plateNotices.indices, id: \.self) { index in
            PlateNoticeNotification(notice: state.plateNotices[index])
        }
        if let problem = state.problem {
            let named = problem.objects.compactMap { mesh in state.sceneObjects.first { $0.mesh == mesh } }
            PlateProblemNotification(
                problem: problem,
                objectNames: named.map { $0.displayName() },
                onJumpTo: { actions.jumpToObjects(problem.objects) },
                onClose: onDismissProblem
            )
        }
        // ArrangeJob's, OrientJob's and FillBedJob's notifications.
        ForEach(state.zeroSizeObjects.indices, id: \.self) { index in
            ZeroSizeObjectNotification(name: state.zeroSizeObjects[index]) { actions.closeZeroSizeObject(index) }
        }
        if let job = state.arrangeOngoing { ArrangeOngoingNotification(job: job, onClose: actions.closeArrangeOngoing) }
        if let progress = state.plateJob { PlateJobNotification(progress: progress, onCancel: actions.cancelPlateJob) }
        let slicing = state.slicing
        UpdatedItemsInfoNotification(count: state.cutPartsLoaded, loads: state.cutPartsLoads)
        SliceCompletedNotification(completions: state.slicesCompleted, sliceRunning: slicing != nil) { DailyTipsPanel(expanded: showHints, onExpand: onShowHints) }
        SliceCancelledNotification(cancellations: state.slicesCancelled, sliceRunning: slicing != nil) { DailyTipsPanel(expanded: showHints, onExpand: onShowHints) }
        if let slicing {
            let fraction = slicing.progress?.fraction ?? 0
            SlicingNotification(
                job: AnyHashable(slicing.jobId),
                title: slicing.cancelling ? PrepareStrings.slicingCancelling : PrepareStrings.slicingProgress(Double(fraction * 100).roundToInt()),
                detail: slicing.progress?.detail,
                progress: fraction,
                cancelLabel: PrepareStrings.cancel,
                onCancel: onCancelSlicing,
                showHints: showHints,
                onShowHints: onShowHints
            )
        } else {
            if let info = state.objectInfo { ObjectInfoNotification(info: info, imperial: imperial, onRepair: onRepairObject) }
        }
    }
}

/// What the buttons and links of the 3D editor's notifications do (NotificationManager).
final class NotificationActions: @unchecked Sendable {
    /// The close button of the advice to arrange a plate printed by object.
    let closeSeqPrintInfo: () -> Void
    /// The export's notification closes.
    let closeExportFinished: () -> Void
    /// A notice of the engine shown as a notification closes.
    let closeNotice: (SettingsDialog) -> Void
    /// "Simplify model", and the close button, of the advice to simplify an object.
    let simplify: (ScenePath) -> Void
    let closeSimplifySuggestion: (ScenePath) -> Void
    /// "Detail." (true), and the close button, of "Configuration can update now.".
    let profileUpdates: (_ detail: Bool) -> Void
    /// The close button of a forced update's "Configuration package: ... updated to ...".
    let closeProfileUpdateInstalled: (ProfileUpdate) -> Void
    /// "Jump to" of a slicing error: the objects it names.
    let jumpToObjects: ([ScenePath]) -> Void
    /// The Cancel of an arrangement's, an orientation's or a bed fill's progress.
    let cancelPlateJob: () -> Void
    /// "Arranging..." of the job numbered so closes, and the warning of an object without area at an index.
    let closeArrangeOngoing: (Int64) -> Void
    let closeZeroSizeObject: (Int) -> Void

    init(
        closeSeqPrintInfo: @escaping () -> Void = {},
        closeExportFinished: @escaping () -> Void = {},
        closeNotice: @escaping (SettingsDialog) -> Void = { _ in },
        simplify: @escaping (ScenePath) -> Void = { _ in },
        closeSimplifySuggestion: @escaping (ScenePath) -> Void = { _ in },
        profileUpdates: @escaping (_ detail: Bool) -> Void = { _ in },
        closeProfileUpdateInstalled: @escaping (ProfileUpdate) -> Void = { _ in },
        jumpToObjects: @escaping ([ScenePath]) -> Void = { _ in },
        cancelPlateJob: @escaping () -> Void = {},
        closeArrangeOngoing: @escaping (Int64) -> Void = { _ in },
        closeZeroSizeObject: @escaping (Int) -> Void = { _ in }
    ) {
        self.closeSeqPrintInfo = closeSeqPrintInfo
        self.closeExportFinished = closeExportFinished
        self.closeNotice = closeNotice
        self.simplify = simplify
        self.closeSimplifySuggestion = closeSimplifySuggestion
        self.profileUpdates = profileUpdates
        self.closeProfileUpdateInstalled = closeProfileUpdateInstalled
        self.jumpToObjects = jumpToObjects
        self.cancelPlateJob = cancelPlateJob
        self.closeArrangeOngoing = closeArrangeOngoing
        self.closeZeroSizeObject = closeZeroSizeObject
    }

    static let none = NotificationActions()
}

/// GLGizmoEmboss::create_notification_not_valid_font(): the text's font is
/// not on the phone, and only another font can be chosen. The phone picks no
/// similar font, so both names are the one the project gave.
private struct UnknownFontNotification: View {
    let name: String
    let onClose: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        OrcaNotification(level: .warning, onClose: onClose) {
            OrcaNotificationText(
                catalog.format(
                    OrcaText(
                        msgid: "Can't load exactly same font (\"%1%\"). Application selected a similar one (\"%2%\"). You have to specify font for enable edit text.",
                        args: [name, name]
                    )
                )
            )
        }
    }
}

/// Plater::show_object_info(): the texts of OrcaSlicer's catalogue, line by
/// line, the mesh errors in the error colour; open edges colour the notification
/// as a warning with " (Repair)" (bbl_show_objectsinfo_notification()). It shows
/// every line from the start (set_Multiline(true)); closed, it stays away until
/// the selection or what it tells of it changes.
private struct ObjectInfoNotification: View {
    let info: ObjectInfo
    let imperial: Bool
    let onRepair: () -> Void
    // remember(info)
    @State private var closed = Remembered(false)
    @State private var redraws = 0
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let keys: [AnyHashable?] = [info]
        let _ = redraws
        if !closed.value(keys) {
            let close = {
                closed.set(true, keys)
                redraws += 1
            }
            switch info {
            case .count(let count):
                OrcaNotification(onClose: close, multiline: true) {
                    let text = catalog.format(OrcaText(msgid: "Number of currently selected objects: %1%\n", args: [String(count.objects)]))
                    OrcaNotificationText(trimEnd(text, "\n"))
                }
            case .partCount(let count):
                OrcaNotification(onClose: close, multiline: true) {
                    let text = catalog.format(OrcaText(msgid: "Number of currently selected parts: %1%\n", args: [String(count.parts)]))
                    OrcaNotificationText(trimEnd(text, "\n"))
                }
            case .single(let single):
                singleNotification(single, close)
            }
        }
    }

    @ViewBuilder
    private func singleNotification(_ info: ObjectInfo.Single, _ close: @escaping () -> Void) -> some View {
        let koef = imperial ? ImperialUnits.mmToIn : 1.0
        let name = info.part.map { info.plateObject.volumeName(at: $0, catalog: catalog) } ?? info.plateObject.displayName()
        let text = catalog.format([
            OrcaText(msgid: info.part != nil ? "Part name: %1%\n" : "Object name: %1%\n", args: [name]),
            OrcaText(
                msgid: imperial ? "Size: %1% x %2% x %3% in\n" : "Size: %1% x %2% x %3% mm\n",
                args: [info.size.x, info.size.y, info.size.z].map { cppNumber($0 * koef) }
            ),
            OrcaText(msgid: imperial ? "Volume: %1% in³\n" : "Volume: %1% mm³\n", args: [cppNumber(info.volume * pow(koef, 3))]),
            OrcaText(msgid: "Triangles: %1%\n", args: [String(info.facets)]),
        ])
        // ObjectList::get_mesh_errors_info(): the errors the repair fixed, and
        // the open edges before them with the tip while there are any.
        let repaired = info.repairedErrors > 0
            ? catalog.format(
                OrcaText(
                    msgid: "%1$d error repaired",
                    args: [String(info.repairedErrors)],
                    msgidPlural: "%1$d errors repaired",
                    count: Int64(info.repairedErrors)
                )
            )
            : ""
        let errors = info.openEdges > 0
            ? catalog.format(
                OrcaText(
                    msgid: "Error: %1$d non-manifold edge.",
                    args: [String(info.openEdges)],
                    msgidPlural: "Error: %1$d non-manifold edges.",
                    count: info.openEdges
                )
            ) + (!repaired.isEmpty ? "\n" + repaired : "") +
            "\n" + catalog.translate("Tips:") + "\n" + catalog.translate("Use \"Fix Model\" to repair the mesh.")
            : repaired
        OrcaNotification(
            level: info.openEdges > 0 ? .warning : .regular,
            onClose: close,
            multiline: true
        ) {
            let lines = trimEnd(text, "\n").components(separatedBy: "\n")
            ForEach(lines.indices, id: \.self) { index in
                OrcaNotificationText(lines[index], emphasized: index == 0)
            }
            if !errors.isEmpty {
                let errorLines = errors.components(separatedBy: "\n")
                ForEach(errorLines.indices, id: \.self) { index in
                    OrcaNotificationText(errorLines[index], error: true)
                }
            }
            // bbl_show_objectsinfo_notification(): " (Repair)" while there are open edges.
            if info.openEdges > 0 {
                OrcaNotificationLink(catalog.translate(" (Repair)").trim(), onClick: onRepair)
            }
        }
    }
}

/// OrcaSlicer's toolbars over the 3D view, in its order: the main toolbar
/// (GLCanvas3D::_init_main_toolbar), a separator, the gizmos a single-filament
/// FFF printer shows (GLGizmosManager::get_selectable_idxs), a separator, and
/// the assembly view toolbar. The calibration cube follows Add. Tools whose
/// features the app does not have yet stay disabled. The [gizmoTools] stand
/// in their own column on a wide canvas, and the row then shrinks its tools to
/// fit ([fitted]).
private struct CanvasToolbar: View {
    let state: PrepareUiState
    let onAddModel: () -> Void
    let onAddCalibrationCube: () -> Void
    let onAddPlate: () -> Void
    let onAutoOrient: () -> Void
    let onAddInstance: () -> Void
    let onRemoveInstance: () -> Void
    let onSplit: (ObjectEdit) -> Void
    let onToggleArrange: () -> Void
    var onToggleLayerEditing: () -> Void = {}
    var gizmoTools: GizmoTools? = nil
    var onOpenAssemblyView: () -> Void = {}
    var selectionMode: Bool = false
    var onToggleSelectionMode: () -> Void = {}
    var fitted: Bool = false

    var body: some View {
        if fitted {
            OrcaFittedCanvasToolbar(vertical: false) {
                mainTools
            }
        } else {
            OrcaCanvasToolbar {
                mainTools
            }
        }
    }

    private var mainTools: MainTools {
        MainTools(
            state: state,
            onAddModel: onAddModel,
            onAddCalibrationCube: onAddCalibrationCube,
            onAddPlate: onAddPlate,
            onAutoOrient: onAutoOrient,
            onAddInstance: onAddInstance,
            onRemoveInstance: onRemoveInstance,
            onSplit: onSplit,
            onToggleArrange: onToggleArrange,
            onToggleLayerEditing: onToggleLayerEditing,
            gizmoTools: gizmoTools,
            onOpenAssemblyView: onOpenAssemblyView,
            selectionMode: selectionMode,
            onToggleSelectionMode: onToggleSelectionMode,
            fitted: fitted
        )
    }
}

/// The tools of [CanvasToolbar], in a row of either kind.
///
/// iOS: `fitted` tells the module's own tool, the selection mode's, that the
/// row gives the tools their size, which the design system's tools know of
/// their toolbar.
private struct MainTools: View {
    let state: PrepareUiState
    let onAddModel: () -> Void
    let onAddCalibrationCube: () -> Void
    let onAddPlate: () -> Void
    let onAutoOrient: () -> Void
    let onAddInstance: () -> Void
    let onRemoveInstance: () -> Void
    let onSplit: (ObjectEdit) -> Void
    let onToggleArrange: () -> Void
    let onToggleLayerEditing: () -> Void
    let gizmoTools: GizmoTools?
    let onOpenAssemblyView: () -> Void
    let selectionMode: Bool
    let onToggleSelectionMode: () -> Void
    let fitted: Bool

    var body: some View {
        // A phone's Ctrl and Shift for the canvas's selection: a tap adds a copy or takes it out,
        // and a finger over empty space draws the selection rectangle (GLSelectionRectangle).
        ModuleCanvasTool(
            image: Image(selectionModeIcon, bundle: .module),
            contentDescription: PrepareStrings.toolbarSelectionMode,
            onClick: onToggleSelectionMode,
            selected: selectionMode,
            fitted: fitted
        )
        OrcaCanvasToolbarSeparator()
        OrcaCanvasTool(.toolbarOpen, contentDescription: PrepareStrings.addModel, onClick: onAddModel, enabled: state.canEditPlate)
        OrcaCanvasTool(.tab3dActive, contentDescription: PrepareStrings.addCalibrationCube, onClick: onAddCalibrationCube, enabled: state.canEditPlate)
        OrcaCanvasTool(.toolbarAddPlate, contentDescription: PrepareStrings.toolbarAddPlate, onClick: onAddPlate, enabled: state.canAddPlate)
        OrcaCanvasTool(.toolbarOrient, contentDescription: PrepareStrings.toolbarOrient, onClick: onAutoOrient, enabled: state.canArrange)
        OrcaCanvasTool(
            .toolbarArrange,
            contentDescription: PrepareStrings.toolbarArrange,
            onClick: onToggleArrange,
            enabled: state.canArrange,
            selected: state.arrangeOptionsOpen
        )
        OrcaCanvasToolbarSeparator()
        OrcaCanvasTool(
            .instanceAdd,
            contentDescription: PrepareStrings.toolbarAddInstance,
            onClick: onAddInstance,
            enabled: state.canCopy
        )
        OrcaCanvasTool(
            .instanceRemove,
            contentDescription: PrepareStrings.toolbarRemoveInstance,
            onClick: onRemoveInstance,
            enabled: state.canRemoveCopy
        )
        // Plater::split_object() and split_volume() of the selected object.
        OrcaCanvasTool(
            .splitObjects,
            contentDescription: PrepareStrings.toolbarSplitObjects,
            onClick: { onSplit(.splitToObjects) },
            enabled: state.canSplitToObjects
        )
        OrcaCanvasTool(
            .splitParts,
            contentDescription: PrepareStrings.toolbarSplitParts,
            onClick: { onSplit(.splitToParts) },
            enabled: state.canSplitToParts
        )
        // Plater::can_layers_editing(): one object selected, standing above the bed.
        OrcaCanvasTool(
            .toolbarVariableLayerHeight,
            contentDescription: PrepareStrings.toolbarVariableLayerHeight,
            onClick: onToggleLayerEditing,
            enabled: state.canEditLayers || state.layerEditing != nil,
            selected: state.layerEditing != nil
        )
        if let gizmoTools {
            OrcaCanvasToolbarSeparator()
            gizmoTools
        }
        OrcaCanvasToolbarSeparator()
        // The assembly view toolbar's "Assembly View" (EVT_GLVIEWTOOLBAR_ASSEMBLE), which Plater::has_assmeble_view() enables.
        OrcaCanvasTool(
            .toolbarAssemble,
            contentDescription: PrepareStrings.toolbarAssemblyView,
            onClick: onOpenAssemblyView,
            enabled: state.canOpenAssemblyView
        )
    }
}

/// The gizmos a single-filament FFF printer shows (GLGizmosManager::get_selectable_idxs), in a row or a column.
private struct GizmoTools: View {
    let state: PrepareUiState
    let onTogglePainting: (PaintKind) -> Void
    let onToggleGizmo: (PlateGizmo) -> Void
    let onToggleCut: () -> Void
    let onToggleText: () -> Void
    let onToggleMeasure: () -> Void
    let onToggleBrimEars: () -> Void
    let onToggleMeshBoolean: () -> Void
    let onToggleAssembly: () -> Void
    @Environment(\.orcaCatalog) private var catalog

    private func gizmo(_ icon: OrcaIconName, _ name: String, _ gizmo: PlateGizmo?) -> OrcaCanvasTool {
        OrcaCanvasTool(
            icon,
            contentDescription: name,
            onClick: { if let gizmo { onToggleGizmo(gizmo) } },
            enabled: gizmo.map { state.canOpen($0) } == true,
            selected: gizmo != nil && state.gizmo == gizmo
        )
    }

    var body: some View {
        gizmo(.toolbarMove, PrepareStrings.gizmoMove, .move)
        gizmo(.toolbarRotate, PrepareStrings.gizmoRotate, .rotate)
        gizmo(.toolbarScale, PrepareStrings.gizmoScale, .scale)
        gizmo(.toolbarFlatten, PrepareStrings.gizmoLayOnFace, .layOnFace)
        // GLGizmoCut3D: on_is_activable() is a single full instance selected,
        // but for the dowel a cut made an object of; simple mode has no Cut.
        if state.cutSelectable {
            OrcaCanvasTool(
                .toolbarCut,
                contentDescription: PrepareStrings.gizmoCut,
                onClick: onToggleCut,
                enabled: state.canCut,
                selected: state.cut != nil
            )
        }
        // GLGizmoMeshBoolean: two volumes of the selected copy joined, subtracted or intersected.
        OrcaCanvasTool(
            .toolbarMeshboolean,
            contentDescription: PrepareStrings.gizmoMeshBoolean,
            onClick: onToggleMeshBoolean,
            enabled: state.canMeshBoolean || state.meshBoolean != nil,
            selected: state.meshBoolean != nil
        )
        // GLGizmoFdmSupports: supports are enforced or blocked where they are painted.
        OrcaCanvasTool(
            .toolbarSupport,
            contentDescription: PrepareStrings.gizmoSupportPainting,
            onClick: { onTogglePainting(.supports) },
            enabled: state.canPaintFacets,
            selected: state.painting?.kind == .supports
        )
        // GLGizmoSeam: the seam is enforced or blocked where it is painted.
        OrcaCanvasTool(
            .toolbarSeam,
            contentDescription: PrepareStrings.gizmoSeamPainting,
            onClick: { onTogglePainting(.seam) },
            enabled: state.canPaintFacets,
            selected: state.painting?.kind == .seam
        )
        // GLGizmoFuzzySkin: the walls get fuzzy skin where it is painted.
        OrcaCanvasTool(
            .toolbarFuzzySkinPaint,
            contentDescription: PrepareStrings.gizmoFuzzySkinPainting,
            onClick: { onTogglePainting(.fuzzySkin) },
            enabled: state.canPaintFacets,
            selected: state.painting?.kind == .fuzzySkin
        )
        // GLGizmoTextureDisplacement: painted texture layers baked into relief.
        OrcaCanvasTool(
            .toolbarTextureDisplacement,
            contentDescription: catalog.translate("Texture displacement"),
            onClick: { onTogglePainting(.textureDisplacement) },
            enabled: state.canPaintFacets,
            selected: state.painting?.kind == .textureDisplacement
        )
        // GLGizmoMmuSegmentation: the object is painted with the filaments of the plate;
        // on_is_selectable(): the toolbar has it with more than one filament.
        if state.filamentColors.count > 1 {
            OrcaCanvasTool(
                .mmuSegmentation,
                contentDescription: PrepareStrings.gizmoColorPainting,
                onClick: { onTogglePainting(.color) },
                enabled: state.canPaint,
                selected: state.painting?.kind == .color
            )
        }
        // GLGizmoEmboss: the tool opens on the selected text, or adds a text.
        OrcaCanvasTool(
            .toolbarText,
            contentDescription: PrepareStrings.gizmoEmboss,
            onClick: onToggleText,
            enabled: state.canEditPlate,
            selected: state.text != nil
        )
        // GLGizmoMeasure: the selected volumes are measured.
        OrcaCanvasTool(
            .toolbarMeasure,
            contentDescription: PrepareStrings.gizmoMeasure,
            onClick: onToggleMeasure,
            enabled: state.canMeasure,
            selected: state.measure != nil && state.measure?.assembly == nil
        )
        // GLGizmoAssembly: two selected volumes are assembled.
        OrcaCanvasTool(
            .toolbarAssembly,
            contentDescription: PrepareStrings.gizmoAssembly,
            onClick: onToggleAssembly,
            enabled: state.canAssemble,
            selected: state.measure?.assembly != nil
        )
        // GLGizmoBrimEars: ears of the brim placed under the selected copy.
        OrcaCanvasTool(
            .toolbarBrimears,
            contentDescription: PrepareStrings.gizmoBrimEars,
            onClick: onToggleBrimEars,
            enabled: state.canEditBrimEars,
            selected: state.brimEars != nil
        )
    }
}

/// GLGizmoMmuSegmentation's window while it is open: the filaments, with the
/// eraser in place of the desktop's Shift, the tool — circle, sphere,
/// triangles, height range, fill or gap fill — with its brush size and
/// "Vertical" / "Horizontal", the fill's "Edge detection" and smart fill angle,
/// the height range's height, or the gap area and "Perform", "Section view",
/// "Erase all" and "Done".
private struct PaintingPanel: View {
    let state: PrepareUiState
    let painting: PaintingMode
    let actions: PaintingActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    var body: some View {
        let colors = theme.colors
        PaintingPanelFrame(title: PrepareStrings.gizmoColorPainting, done: PrepareStrings.paintingDone, onDone: actions.close) {
            Text(catalog.translate("Filaments"))
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
            HStack(alignment: .center, spacing: 8) {
                // GLGizmoMmuSegmentation::EXTRUDERS_LIMIT: the first 16 filaments alone.
                let shown = Array(state.filamentColors.prefix(mmuExtrudersLimit))
                ForEach(shown.indices, id: \.self) { index in
                    let filament = index + 1
                    FilamentSwatch(number: filament, color: rgbaColor(shown[index]), chosen: painting.state == filament) {
                        actions.setState(filament)
                    }
                }
                // The eraser takes the paint off again, as the desktop gizmo does
                // with Shift (EnforcerBlockerType::NONE).
                OrcaButton(
                    PrepareStrings.paintingEraser,
                    onClick: { actions.setState(PaintState.none) },
                    style: painting.state == PaintState.none ? .confirm : .regular,
                    size: .compact
                )
            }
            .padding(.vertical, 6)
            FilamentRemap(state: state, painting: painting, actions: actions)
            Text(catalog.translate("Tool type"))
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body12)
            PaintingChoices(
                items: [
                    (PaintTool.circle, catalog.translate("Circle")),
                    (PaintTool.brush, catalog.translate("Sphere")),
                    (PaintTool.triangle, catalog.translate("Triangle")),
                    (PaintTool.heightRange, catalog.translate("Height Range")),
                    (PaintTool.bucket, catalog.translate("Fill")),
                    (PaintTool.gapFill, catalog.translate("Gap Fill")),
                ],
                selected: painting.tool,
                onSelect: actions.setTool
            )
            switch painting.tool {
            case .circle, .brush, .triangle:
                if painting.tool != .triangle {
                    PaintingSlider(
                        label: catalog.translate("Brush size"),
                        value: Float(painting.radius),
                        range: Float(painting.radiusMin)...brushMax,
                        text: localizedFixed(painting.radius, 2, locale),
                        onChange: { actions.setRadius(Double($0)) }
                    )
                }
                PaintingCheck(text: catalog.translate("Vertical"), checked: painting.verticalOnly, onChange: actions.setVerticalOnly)
                PaintingCheck(text: catalog.translate("Horizontal"), checked: painting.horizontalOnly, onChange: actions.setHorizontalOnly)
            case .bucket:
                if painting.edgeDetection {
                    PaintingSlider(
                        label: catalog.translate("Smart fill angle"),
                        value: Float(painting.fillAngle),
                        range: smartFillAngleMin...smartFillAngleMax,
                        text: localizedFixed(painting.fillAngle, 0, locale) + "°",
                        onChange: { actions.setFillAngle(Double($0)) }
                    )
                }
                PaintingCheck(text: catalog.translate("Edge detection"), checked: painting.edgeDetection, onChange: actions.setEdgeDetection)
            case .heightRange:
                PaintingSlider(
                    label: catalog.translate("Height range"),
                    value: Float(painting.cursorHeight),
                    range: cursorHeightMin...cursorHeightMax,
                    text: localizedFixed(painting.cursorHeight, 2, locale) + " " + PrepareStrings.unitMm,
                    onChange: { actions.setCursorHeight(Double($0)) }
                )
            case .gapFill:
                PaintingSlider(
                    label: catalog.translate("Gap area"),
                    value: Float(painting.gapArea),
                    range: gapAreaMin...gapAreaMax,
                    text: localizedFixed(painting.gapArea, 2, locale),
                    onChange: { actions.setGapArea(Double($0)) }
                )
                OrcaButton(catalog.translate("Apply"), onClick: actions.fillGaps, size: .compact)
            case .fill:
                EmptyView()
            }
            OrcaButton(catalog.translate("Erase all"), onClick: actions.clear, size: .compact, enabled: painting.painted)
                .padding(.top, 4)
        }
    }
}

/// render_filament_remap_ui(): "Remap filaments", folded until opened, with a
/// swatch per filament the object uses, which shows the one it is to become;
/// a tap opens "To:" with every filament. "Remap" applies the mapping, "Reset"
/// drops it.
///
/// iOS: "To:" opens as a popover at the swatch, where Android's DropdownMenu
/// drops down under it.
private struct FilamentRemap: View {
    let state: PrepareUiState
    let painting: PaintingMode
    let actions: PaintingActions
    @State private var open = false
    @State private var choosing: Int?
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = state.filamentColors.prefix(mmuExtrudersLimit).map(rgbaColor)
        let hasMapping = painting.remap.enumerated().contains { source, target in source != target }
        Button { open.toggle() } label: {
            HStack(alignment: .center, spacing: 0) {
                Text(catalog.translate("Remap filaments"))
                    .foregroundStyle(theme.colors.onCanvasPanel)
                    .font(theme.typography.body12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: open ? "▴" : "▾")
                    .foregroundStyle(theme.colors.textSide)
                    .font(theme.typography.body12)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.clickable)
        if open {
            FlowRow(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(state.paintedFilaments.indices, id: \.self) { position in
                    let source = state.paintedFilaments[position]
                    let target = painting.remap.getOrNull(source) ?? source
                    ZStack(alignment: .topTrailing) {
                        FilamentSwatch(number: source + 1, color: colors.getOrNull(source) ?? theme.colors.accent, chosen: choosing == source) {
                            choosing = source
                        }
                        // The bubble of the filament it is to become.
                        if target != source {
                            Circle()
                                .fill(colors.getOrNull(target) ?? theme.colors.accent)
                                .overlay(Circle().strokeBorder(theme.colors.border, lineWidth: 1))
                                .frame(width: 12, height: 12)
                                .allowsHitTesting(false)
                        }
                    }
                    .popover(isPresented: Binding(get: { choosing == source }, set: { if !$0 { choosing = nil } })) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(catalog.translate("To:"))
                                .foregroundStyle(theme.colors.onCanvasPanel)
                                .font(theme.typography.body12)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                            FlowRow(horizontalSpacing: 8, verticalSpacing: 8) {
                                ForEach(colors.indices, id: \.self) { index in
                                    FilamentSwatch(number: index + 1, color: colors[index], chosen: index == target) {
                                        actions.setRemap(source, index)
                                        choosing = nil
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                        }
                        .padding(.vertical, 8)
                        .presentationCompactAdaptation(.popover)
                        .presentationBackground(theme.colors.window)
                    }
                }
            }
            HStack(spacing: 8) {
                OrcaButton(catalog.translate("Remap"), onClick: actions.remap, size: .compact, enabled: hasMapping)
                if hasMapping { OrcaButton(catalog.translate("Reset"), onClick: actions.resetRemap, size: .compact) }
            }
            .padding(.vertical, 6)
        }
    }
}

/// GLGizmoFdmSupports' window while it is open: whether the finger enforces or
/// blocks supports or takes them off (the left and right mouse buttons and
/// Shift of the desktop, as buttons a thumb reaches), the tool — circle,
/// sphere, smart fill or gap fill — with its brush size, fill angle or gap
/// area and "Perform", painting on highlighted overhangs only, the overhang
/// highlight, "Erase all" and "Done".
private struct SupportPaintingPanel: View {
    let painting: PaintingMode
    let actions: PaintingActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    var body: some View {
        PaintingPanelFrame(title: PrepareStrings.gizmoSupportPainting, done: catalog.translate("Done"), onDone: actions.close) {
            PaintingChoices(
                items: [
                    (PaintState.enforcer, catalog.translate("Enforce supports")),
                    (PaintState.blocker, catalog.translate("Block supports")),
                    (PaintState.none, catalog.translate("Erase")),
                ],
                selected: painting.state,
                onSelect: actions.setState
            )
            Text(catalog.translate("Tool type"))
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
            PaintingChoices(
                items: [
                    (PaintTool.circle, catalog.translate("Circle")),
                    (PaintTool.brush, catalog.translate("Sphere")),
                    (PaintTool.fill, catalog.translate("Fill")),
                    (PaintTool.gapFill, catalog.translate("Gap Fill")),
                ],
                selected: painting.tool,
                onSelect: actions.setTool
            )
            if painting.tool == .gapFill {
                PaintingSlider(
                    label: catalog.translate("Gap area"),
                    value: Float(painting.gapArea),
                    range: gapAreaMin...gapAreaMax,
                    text: localizedFixed(painting.gapArea, 2, locale),
                    onChange: { actions.setGapArea(Double($0)) }
                )
                OrcaButton(catalog.translate("Apply"), onClick: actions.fillGaps, size: .compact)
            } else if painting.tool == .fill {
                PaintingSlider(
                    label: catalog.translate("Smart fill angle"),
                    value: Float(painting.fillAngle),
                    range: smartFillAngleMin...smartFillAngleMax,
                    text: localizedFixed(painting.fillAngle, 0, locale) + "°",
                    onChange: { actions.setFillAngle(Double($0)) }
                )
            } else {
                PaintingSlider(
                    label: catalog.translate("Brush size"),
                    value: Float(painting.radius),
                    range: Float(painting.radiusMin)...brushMax,
                    text: localizedFixed(painting.radius, 2, locale),
                    onChange: { actions.setRadius(Double($0)) }
                )
            }
            if painting.tool != .gapFill {
                // Allows painting only on facets selected by "Highlight overhang areas".
                PaintingCheck(text: catalog.translate("On highlighted overhangs only"), checked: painting.overhangsOnly, onChange: actions.setOverhangsOnly)
            }
            PaintingSlider(
                label: catalog.translate("Highlight overhangs"),
                value: Float(painting.highlightAngle),
                range: 0...90,
                text: localizedFixed(painting.highlightAngle, 0, locale),
                onChange: { actions.setHighlightAngle(Double($0)) }
            )
            OrcaButton(catalog.translate("Erase all"), onClick: actions.clear, size: .compact, enabled: painting.painted)
                .padding(.top, 4)
        }
    }
}

/// GLGizmoSeam's window while it is open: whether the finger enforces or
/// blocks the seam or takes it off, the circle or the sphere with its brush
/// size, "Vertical", "Erase all" and "Done".
private struct SeamPaintingPanel: View {
    let painting: PaintingMode
    let actions: PaintingActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    var body: some View {
        PaintingPanelFrame(title: PrepareStrings.gizmoSeamPainting, done: catalog.translate("Done"), onDone: actions.close) {
            PaintingChoices(
                items: [
                    (PaintState.enforcer, catalog.translate("Enforce seam")),
                    (PaintState.blocker, catalog.translate("Block seam")),
                    (PaintState.none, catalog.translate("Erase")),
                ],
                selected: painting.state,
                onSelect: actions.setState
            )
            Text(catalog.translate("Tool type"))
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
            PaintingChoices(
                items: [
                    (PaintTool.circle, catalog.translate("Circle")),
                    (PaintTool.brush, catalog.translate("Sphere")),
                ],
                selected: painting.tool,
                onSelect: actions.setTool
            )
            PaintingSlider(
                label: catalog.translate("Brush size"),
                value: Float(painting.radius),
                range: Float(painting.radiusMin)...brushMax,
                text: localizedFixed(painting.radius, 2, locale),
                onChange: { actions.setRadius(Double($0)) }
            )
            PaintingCheck(text: catalog.translate("Vertical"), checked: painting.verticalOnly, onChange: actions.setVerticalOnly)
            OrcaButton(catalog.translate("Erase all"), onClick: actions.clear, size: .compact, enabled: painting.painted)
                .padding(.top, 4)
        }
    }
}

/// GLGizmoFuzzySkin's window while it is open: whether the finger adds fuzzy
/// skin or removes it (the left mouse button and Shift of the desktop, as
/// buttons a thumb reaches), the tool — circle, sphere, triangles or smart
/// fill — with its brush size or fill angle, "Erase all", "Done", and the
/// warning while fuzzy skin is disabled for the object, with the link that
/// enables it.
private struct FuzzySkinPaintingPanel: View {
    let painting: PaintingMode
    let actions: PaintingActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme
    @Environment(\.textLocale) private var locale

    var body: some View {
        PaintingPanelFrame(title: PrepareStrings.gizmoFuzzySkinPainting, done: catalog.translate("Done"), onDone: actions.close) {
            PaintingChoices(
                items: [
                    (PaintState.enforcer, catalog.translate("Add fuzzy skin")),
                    (PaintState.none, catalog.translate("Remove fuzzy skin")),
                ],
                selected: painting.state,
                onSelect: actions.setState
            )
            Text(catalog.translate("Tool type"))
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
            PaintingChoices(
                items: [
                    (PaintTool.circle, catalog.translate("Circle")),
                    (PaintTool.brush, catalog.translate("Sphere")),
                    (PaintTool.triangle, catalog.translate("Triangle")),
                    (PaintTool.fill, catalog.translate("Fill")),
                ],
                selected: painting.tool,
                onSelect: actions.setTool
            )
            switch painting.tool {
            case .fill:
                PaintingSlider(
                    label: catalog.translate("Smart fill angle"),
                    value: Float(painting.fillAngle),
                    range: smartFillAngleMin...smartFillAngleMax,
                    text: localizedFixed(painting.fillAngle, 0, locale) + "°",
                    onChange: { actions.setFillAngle(Double($0)) }
                )
            case .triangle:
                EmptyView()
            default:
                PaintingSlider(
                    label: catalog.translate("Brush size"),
                    value: Float(painting.radius),
                    range: Float(painting.radiusMin)...brushMax,
                    text: localizedFixed(painting.radius, 2, locale),
                    onChange: { actions.setRadius(Double($0)) }
                )
            }
            OrcaButton(catalog.translate("Erase all"), onClick: actions.clear, size: .compact, enabled: painting.painted)
                .padding(.top, 4)
            if painting.fuzzySkinDisabled {
                Text(catalog.translate("Warning: Fuzzy skin is disabled, painted fuzzy skin will not take effect!"))
                    .foregroundStyle(theme.colors.warning)
                    .font(theme.typography.body12)
                    .padding(.top, 4)
                OrcaLink(catalog.translate("Enable painted fuzzy skin for this object"), onClick: actions.enableFuzzySkin)
            }
        }
    }
}

/// A check box of a painting tool, the whole row its touch target.
struct PaintingCheck: View {
    private let text: String
    private let checked: Bool
    private let onChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    init(text: String, checked: Bool, onChange: @escaping (Bool) -> Void) {
        self.text = text
        self.checked = checked
        self.onChange = onChange
    }

    var body: some View {
        Toggle(isOn: Binding(get: { checked }, set: { onChange($0) })) {
            HStack(alignment: .center, spacing: 0) {
                OrcaCheckBox(checked: checked, onCheckedChange: nil)
                Text(text)
                    .foregroundStyle(theme.colors.onCanvasPanel)
                    .font(theme.typography.body12)
                    .padding(.leading, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(RowToggleStyle())
    }
}

extension EnvironmentValues {
    /// Which tool windows, by title, the finger folded while their tools are open (LocalToolWindowFolds).
    @Entry var toolWindowFolds: Binding<[String: Bool]>? = nil
}

/// The window of a painting tool: its title with "Done", and its controls,
/// which fold away into the title row so the finger reaches the model under
/// them; the desktop window stands beside the model instead.
/// [folded] are the tool's main actions, which stay in the title row while the
/// controls are folded away, so painting and then using them needs no unfolding.
struct PaintingPanelFrame<Folded: View, Content: View>: View {
    private let title: String
    private let done: String
    private let onDone: () -> Void
    private let folded: Folded?
    private let content: Content
    @Environment(\.toolWindowFolds) private var folds
    @State private var ownExpanded = true
    @Environment(\.orcaTheme) private var theme

    init(
        title: String,
        done: String,
        onDone: @escaping () -> Void,
        @ViewBuilder folded: () -> Folded,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.done = done
        self.onDone = onDone
        self.folded = folded()
        self.content = content()
    }

    init(title: String, done: String, onDone: @escaping () -> Void, @ViewBuilder content: () -> Content) where Folded == EmptyView {
        self.title = title
        self.done = done
        self.onDone = onDone
        folded = nil
        self.content = content()
    }

    var body: some View {
        let expanded = folds.map { $0.wrappedValue[title] != true } ?? ownExpanded
        OrcaGizmoPanel {
            HStack(alignment: .center, spacing: 4) {
                Text(title)
                    .foregroundStyle(theme.colors.onCanvasPanel)
                    .font(theme.typography.head14)
                    .lineLimit(!expanded && folded != nil ? 1 : nil)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // weight(1f): measured after the buttons, which keep their width.
                    .layoutPriority(-1)
                OrcaIconButton(
                    .dropDown,
                    contentDescription: expanded ? PrepareStrings.paintingCollapse : PrepareStrings.paintingExpand,
                    onClick: {
                        if let folds { folds.wrappedValue[title] = expanded } else { ownExpanded.toggle() }
                    },
                    tint: theme.colors.onCanvasPanel
                )
                .rotationEffect(.degrees(expanded ? 180 : 0))
                if !expanded, let folded { folded }
                OrcaButton(done, onClick: onDone, size: .compact)
            }
            if expanded {
                // A window taller than the phone's canvas scrolls, as ImGui's
                // window would grow past it, so its buttons stay in reach.
                ScrollingColumn(maxHeight: screenHeightDp() * toolWindowHeight) { content }
            }
        }
    }
}

/// How much of the screen's height a tool's window takes at most before it scrolls.
private let toolWindowHeight: CGFloat = 0.6

/// How much of the view the texture tool's UV editor takes below the model until it is expanded.
private let uvEditorHeight: CGFloat = 0.55

/// A painting tool's choices, the chosen one filled, wrapping onto more rows as the window needs.
struct PaintingChoices<T: Equatable>: View {
    private let items: [(first: T, second: String)]
    private let selected: T
    private let onSelect: (T) -> Void

    init(items: [(first: T, second: String)], selected: T, onSelect: @escaping (T) -> Void) {
        self.items = items
        self.selected = selected
        self.onSelect = onSelect
    }

    var body: some View {
        FlowRow(horizontalSpacing: 8, verticalSpacing: 4) {
            ForEach(items.indices, id: \.self) { index in
                let item = items[index].first
                OrcaButton(items[index].second, onClick: { onSelect(item) }, style: item == selected ? .confirm : .regular, size: .compact)
            }
        }
        .padding(.vertical, 4)
    }
}

/// A slider of a painting tool with its label before it and its value after it.
struct PaintingSlider: View {
    private let label: String
    private let value: Float
    private let range: ClosedRange<Float>
    private let text: String
    private let onChange: (Float) -> Void
    private let enabled: Bool
    private let onFinished: () -> Void
    @Environment(\.orcaTheme) private var theme

    init(
        label: String,
        value: Float,
        range: ClosedRange<Float>,
        text: String,
        onChange: @escaping (Float) -> Void,
        enabled: Bool = true,
        onFinished: @escaping () -> Void = {}
    ) {
        self.label = label
        self.value = value
        self.range = range
        self.text = text
        self.onChange = onChange
        self.enabled = enabled
        self.onFinished = onFinished
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(enabled ? theme.colors.onCanvasPanel : theme.colors.textDimmed)
                .font(theme.typography.body12)
                .padding(.trailing, 8)
            Slider(
                value: Binding(get: { value }, set: { onChange($0) }),
                in: range,
                onEditingChanged: { editing in if !editing { onFinished() } }
            )
            .tint(theme.colors.accent)
            .disabled(!enabled)
            // weight(1f): measured after the texts, at least Material's 48 points.
            .frame(minWidth: 48, maxWidth: .infinity)
            .layoutPriority(-1)
            Text(text)
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body12)
                .padding(.leading, 8)
        }
    }
}

/// GLGizmoPainterBase::CursorRadiusMax; the least is the tool's own ([PaintingMode.radiusMin]).
private let brushMax: Float = 8.0

/// GLGizmoPainterBase::SmartFillAngleMin and SmartFillAngleMax.
private let smartFillAngleMin: Float = 0
private let smartFillAngleMax: Float = 90

/// GLGizmoPainterBase::CursorHeightMin and CursorHeightMax.
private let cursorHeightMin: Float = 0.1
private let cursorHeightMax: Float = 8

/// TriangleSelectorPatch::GapAreaMin and GapAreaMax.
private let gapAreaMin: Float = 0
private let gapAreaMax: Float = 5

/// GizmoObjectManipulation::do_render_move_window() in world coordinates: the
/// object's position per axis, applied when an input is done, and the button
/// that closes the gizmo. [imperial] units show and take it in inches. In
/// object coordinates a copy is moved by a distance along its own axes
/// ([relative]), a volume takes a position in the object.
private struct MoveGizmoPanel: View {
    let position: ObjectPosition
    let imperial: Bool
    let objectCoordinates: Bool
    let canObjectCoordinates: Bool
    let relative: Bool
    let onCoordinates: (Bool) -> Void
    let onSetPosition: (_ axis: Int, _ value: Double) -> Void
    let onTranslate: (_ axis: Int, _ value: Double) -> Void
    let onDone: () -> Void
    var onFieldFocus: (SidebarField, Int, Bool) -> Void = { _, _, _ in }
    /// captionWidth()'s widest word, as the layout measured it.
    @State private var widestWord: CGFloat = 0
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        // do_render_move_window(): "World coordinates" and, for a single copy, "Object coordinates".
        let modes = canObjectCoordinates ? [false, true] : [false]
        let world = catalog.translate("World")
        let objectCs = catalog.translate("Object")
        // The captions' column is as wide as both captions need, as the window measures them.
        let translate = catalog.translate("Relative")
        // A group's "Position" starts at zero and moves it by what is typed.
        let positionCaption = PrepareStrings.gizmoPosition
        let labelWidth = max(PositionLabelWidth, widestWord)
        OrcaGizmoPanel {
            OrcaComboBox(
                items: modes,
                selected: objectCoordinates && canObjectCoordinates,
                label: { $0 ? objectCs : world },
                onSelect: onCoordinates
            )
            .padding(.bottom, 4)
            HStack(alignment: .center, spacing: 0) {
                Spacer().frame(width: labelWidth)
                AxisHeaders()
            }
            if objectCoordinates && relative {
                // In object coordinates the copy moves by what is typed along its own axes.
                GizmoValueRow(
                    label: translate,
                    values: [0.0, 0.0, 0.0],
                    unit: lengthUnit(imperial, catalog),
                    labelWidth: labelWidth,
                    onValue: { axis, value in onTranslate(axis, value * inputKoef(imperial)) },
                    onFocus: { axis, focused in onFieldFocus(.position, axis, focused) }
                )
            } else {
                GizmoValueRow(
                    label: positionCaption,
                    values: [position.x, position.y, position.z].map { $0 * displayKoef(imperial) },
                    unit: lengthUnit(imperial, catalog),
                    labelWidth: labelWidth,
                    onValue: { axis, value in onSetPosition(axis, value * inputKoef(imperial)) },
                    onFocus: { axis, focused in onFieldFocus(.position, axis, focused) }
                )
            }
            GizmoPanelFooter(onDone: onDone)
        }
        .background { CaptionWidth(captions: [translate, positionCaption], font: theme.typography.body13) { widestWord = $0 } }
    }
}

/// What the arrange options window does.
final class ArrangeActions: @unchecked Sendable {
    let toggle: () -> Void
    let change: (ArrangeSettings) -> Void
    let reset: () -> Void
    let arrange: () -> Void
    /// The window over a printer without the lidar turns "Avoid extrusion calibration region" off.
    let clearCalibrationRegion: () -> Void

    init(
        toggle: @escaping () -> Void,
        change: @escaping (ArrangeSettings) -> Void,
        reset: @escaping () -> Void,
        arrange: @escaping () -> Void,
        clearCalibrationRegion: @escaping () -> Void = {}
    ) {
        self.toggle = toggle
        self.change = change
        self.reset = reset
        self.arrange = arrange
        self.clearCalibrationRegion = clearCalibrationRegion
    }
}

/// GLCanvas3D::_render_arrange_menu() for FFF printers: the spacing slider and
/// its input, auto spacing at 0, the rotation, materials, and Y-axis options,
/// and the Arrange and Reset buttons. "Avoid extrusion calibration region"
/// shows for a Bambu Lab printer with the lidar ([lidar]); over another
/// printer the window turns it off.
///
/// iOS: the spacing slider is iOS's, in the accent colour; its track's
/// inactive part keeps iOS's grey, where Compose's takes the border colour.
private struct ArrangeOptionsPanel: View {
    let settings: ArrangeSettings
    let lidar: Bool?
    let actions: ArrangeActions
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        OrcaGizmoPanel {
            HStack(alignment: .center, spacing: 0) {
                Text(PrepareStrings.arrangeSpacing)
                    .foregroundStyle(colors.onCanvasPanel)
                    .font(theme.typography.body13)
                Slider(
                    value: Binding(
                        get: { Float(settings.distance) },
                        set: { value in
                            var changed = settings
                            changed.distance = Double(value)
                            actions.change(changed)
                        }
                    ),
                    in: 0...100
                )
                .tint(colors.accent)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 8)
                PositionField(
                    value: settings.distance,
                    onValue: { value in
                        var changed = settings
                        changed.distance = value
                        actions.change(changed)
                    }
                )
                .frame(width: PositionFieldWidth)
            }
            Text(PrepareStrings.arrangeSpacingAuto)
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body12)
            Rectangle()
                .fill(colors.canvasPanelSeparator)
                .frame(height: 1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            ArrangeOption(label: PrepareStrings.arrangeRotation, checked: settings.enableRotation) { checked in
                var changed = settings
                changed.enableRotation = checked
                actions.change(changed)
            }
            ArrangeOption(label: PrepareStrings.arrangeMultiMaterials, checked: settings.allowMultiMaterialsOnSamePlate) { checked in
                var changed = settings
                changed.allowMultiMaterialsOnSamePlate = checked
                actions.change(changed)
            }
            if lidar == true {
                ArrangeOption(label: catalog.translate("Avoid extrusion calibration region"), checked: settings.avoidExtrusionCaliRegion) { checked in
                    var changed = settings
                    changed.avoidExtrusionCaliRegion = checked
                    actions.change(changed)
                }
            }
            // No alignment to the Y axis while rotation is allowed.
            ArrangeOption(
                label: PrepareStrings.arrangeAlignY,
                checked: settings.alignToYAxis && !settings.enableRotation,
                enabled: !settings.enableRotation
            ) { checked in
                var changed = settings
                changed.alignToYAxis = checked
                actions.change(changed)
            }
            Rectangle()
                .fill(colors.canvasPanelSeparator)
                .frame(height: 1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            HStack(spacing: 12) {
                OrcaButton(PrepareStrings.arrange, onClick: actions.arrange, size: .compact)
                OrcaButton(PrepareStrings.arrangeReset, onClick: actions.reset, style: .regular, size: .compact)
            }
        }
        // LaunchedEffect(lidar, settings.avoidExtrusionCaliRegion)
        .onChange(of: lidar == false && settings.avoidExtrusionCaliRegion, initial: true) { _, clear in
            if clear { actions.clearCalibrationRegion() }
        }
    }
}

private struct ArrangeOption: View {
    let label: String
    let checked: Bool
    var enabled: Bool = true
    let onChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            OrcaCheckBox(checked: checked, onCheckedChange: onChange, enabled: enabled)
            Text(label)
                .foregroundStyle(enabled ? theme.colors.onCanvasPanel : theme.colors.textDisabled)
                .font(theme.typography.body13)
        }
    }
}

/// What the rotation window does.
final class RotationActions: @unchecked Sendable {
    let rotateBy: (_ axis: Int, _ degrees: Double) -> Void
    let setRotation: (_ axis: Int, _ degrees: Double) -> Void
    let reset: () -> Void
    let resetToZero: () -> Void

    init(
        rotateBy: @escaping (_ axis: Int, _ degrees: Double) -> Void,
        setRotation: @escaping (_ axis: Int, _ degrees: Double) -> Void,
        reset: @escaping () -> Void,
        resetToZero: @escaping () -> Void
    ) {
        self.rotateBy = rotateBy
        self.setRotation = setRotation
        self.reset = reset
        self.resetToZero = resetToZero
    }
}

/// GizmoObjectManipulation::do_render_rotate_window(): a relative rotation per
/// axis, applied when an input is done and shown as zero again, the rotation of
/// the object per axis, and the buttons that reset the rotation to when the
/// tool opened and to none.
private struct RotateGizmoPanel: View {
    let state: PrepareUiState
    let rotation: Vector3
    let actions: RotationActions
    let onDone: () -> Void
    var onFieldFocus: (SidebarField, Int, Bool) -> Void = { _, _, _ in }
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        OrcaGizmoPanel {
            Text(PrepareStrings.gizmoWorldCoordinates)
                .foregroundStyle(colors.onCanvasPanel)
                .font(theme.typography.body13)
            HStack(alignment: .center, spacing: 0) {
                Spacer().frame(width: RotationLabelWidth)
                AxisHeaders()
            }
            GizmoValueRow(
                label: PrepareStrings.gizmoRotateRelative,
                values: [0.0, 0.0, 0.0],
                unit: PrepareStrings.unitDegrees,
                labelWidth: RotationLabelWidth,
                onValue: actions.rotateBy,
                reset: GizmoReset(icon: .toolbarReset, description: PrepareStrings.gizmoResetRotation, visible: state.canResetRotation, onClick: actions.reset),
                onFocus: { axis, focused in onFieldFocus(.rotation, axis, focused) }
            )
            GizmoValueRow(
                label: PrepareStrings.gizmoRotateAbsolute,
                values: [rotation.x, rotation.y, rotation.z],
                unit: PrepareStrings.unitDegrees,
                labelWidth: RotationLabelWidth,
                onValue: actions.setRotation,
                reset: GizmoReset(
                    icon: .toolbarResetZero,
                    description: PrepareStrings.gizmoResetRotationZero,
                    visible: state.canResetRotationToZero,
                    onClick: actions.resetToZero
                ),
                onFocus: { axis, focused in onFieldFocus(.absoluteRotation, axis, focused) }
            )
            GizmoPanelFooter(onDone: onDone)
        }
    }
}

/// What the scale window does.
final class ScaleActions: @unchecked Sendable {
    let setScale: (_ axis: Int, _ percent: Double) -> Void
    let setSize: (_ axis: Int, _ millimeters: Double) -> Void
    let setUniform: (Bool) -> Void
    let reset: () -> Void
    /// The window's coordinates of a volume selected alone.
    let setCoordinates: (CoordinateSystem) -> Void
    /// "Object coordinates" of a copy, which the move window shares (set_coordinates_type()).
    let setObjectCoordinates: (Bool) -> Void

    init(
        setScale: @escaping (_ axis: Int, _ percent: Double) -> Void,
        setSize: @escaping (_ axis: Int, _ millimeters: Double) -> Void,
        setUniform: @escaping (Bool) -> Void,
        reset: @escaping () -> Void,
        setCoordinates: @escaping (CoordinateSystem) -> Void = { _ in },
        setObjectCoordinates: @escaping (Bool) -> Void = { _ in }
    ) {
        self.setScale = setScale
        self.setSize = setSize
        self.setUniform = setUniform
        self.reset = reset
        self.setCoordinates = setCoordinates
        self.setObjectCoordinates = setObjectCoordinates
    }
}

/// GizmoObjectManipulation::do_render_scale_input_window(): the coordinates
/// it scales in — a volume's world, object or own ones, a single copy's world
/// or its own (the move window's choice too) — scale ratios per axis with the
/// button that resets them, the size per axis, and whether scaling keeps the
/// proportions.
private struct ScaleGizmoPanel: View {
    let state: PrepareUiState
    let scale: Vector3
    let size: Vector3
    let imperial: Bool
    let actions: ScaleActions
    let onDone: () -> Void
    var onFieldFocus: (SidebarField, Int, Bool) -> Void = { _, _, _ in }
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let canReset = sqrt([scale.x, scale.y, scale.z].reduce(0.0) { $0 + pow($1 / 100.0 - 1.0, 2) }) > 0.001
        OrcaGizmoPanel {
            if state.scaleCoordinates == nil && state.canMoveObjectCoordinates {
                // do_render_scale_input_window() of a single copy: "World coordinates" or "Object coordinates".
                let labels = [catalog.translate("World"), catalog.translate("Object")]
                OrcaComboBox(
                    items: [false, true],
                    selected: state.moveObjectCoordinates,
                    label: { labels[$0 ? 1 : 0] },
                    onSelect: actions.setObjectCoordinates
                )
                .padding(.bottom, 4)
            }
            if let coordinates = state.scaleCoordinates {
                // do_render_scale_input_window(): the coordinates a volume scales in.
                let labels: [CoordinateSystem: String] = [
                    .world: catalog.translate("World"),
                    .instance: catalog.translate("Object"),
                    .local: catalog.translate("Part"),
                ]
                OrcaComboBox(
                    items: CoordinateSystem.allCases,
                    selected: coordinates,
                    label: { labels[$0]! },
                    onSelect: actions.setCoordinates
                )
                .padding(.bottom, 4)
            }
            HStack(alignment: .center, spacing: 0) {
                Spacer().frame(width: PositionLabelWidth)
                AxisHeaders()
            }
            GizmoValueRow(
                label: PrepareStrings.gizmoScaleRatio,
                values: [scale.x, scale.y, scale.z],
                unit: PrepareStrings.unitPercent,
                labelWidth: PositionLabelWidth,
                onValue: actions.setScale,
                reset: GizmoReset(icon: .toolbarReset, description: PrepareStrings.gizmoResetScale, visible: canReset, onClick: actions.reset),
                onFocus: { axis, focused in onFieldFocus(.scale, axis, focused) }
            )
            GizmoValueRow(
                label: PrepareStrings.gizmoSize,
                values: [size.x, size.y, size.z].map { $0 * displayKoef(imperial) },
                unit: lengthUnit(imperial, catalog),
                labelWidth: PositionLabelWidth,
                onValue: { axis, value in actions.setSize(axis, value * inputKoef(imperial)) },
                reset: GizmoReset(icon: .toolbarReset, description: "", visible: false, onClick: {}),
                onFocus: { axis, focused in onFieldFocus(.size, axis, focused) }
            )
            HStack(alignment: .center, spacing: 0) {
                OrcaCheckBox(checked: state.uniformScale, onCheckedChange: actions.setUniform)
                Text(PrepareStrings.gizmoUniformScale)
                    .foregroundStyle(theme.colors.onCanvasPanel)
                    .font(theme.typography.body13)
            }
            .padding(.top, 6)
            GizmoPanelFooter(onDone: onDone)
        }
    }
}

/// A reset button at the end of a gizmo window row, shown only when there is something to reset.
private final class GizmoReset {
    let icon: OrcaIconName
    let description: String
    let visible: Bool
    let onClick: () -> Void

    init(icon: OrcaIconName, description: String, visible: Bool, onClick: @escaping () -> Void) {
        self.icon = icon
        self.description = description
        self.visible = visible
        self.onClick = onClick
    }
}

private struct AxisHeaders: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        ForEach(AxisNames.indices, id: \.self) { axis in
            Text(verbatim: AxisNames[axis])
                .foregroundStyle(AxisColors[axis])
                .font(theme.typography.body13)
                .multilineTextAlignment(.center)
                .frame(width: PositionFieldWidth)
                .padding(.leading, 6)
        }
    }
}

/// m_new_unit_string: "in" or "mm".
private func lengthUnit(_ imperial: Bool, _ catalog: OrcaCatalog) -> String { imperial ? catalog.translate("in") : PrepareStrings.unitMm }

/// update_buffered_value() shows millimetres times mm_to_in, and on_change() takes inches times in_to_mm.
func displayKoef(_ imperial: Bool) -> Double { imperial ? ImperialUnits.mmToIn : 1.0 }

func inputKoef(_ imperial: Bool) -> Double { imperial ? ImperialUnits.inToMm : 1.0 }

private struct GizmoValueRow: View {
    let label: String
    let values: [Double]
    let unit: String
    let labelWidth: CGFloat
    let onValue: (_ axis: Int, _ value: Double) -> Void
    var reset: GizmoReset?
    var onFocus: (_ axis: Int, _ focused: Bool) -> Void = { _, _ in }
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label)
                .foregroundStyle(theme.colors.onCanvasPanel)
                .font(theme.typography.body13)
                .frame(width: labelWidth, alignment: .leading)
            ForEach(0..<3, id: \.self) { axis in
                PositionField(
                    value: values[axis],
                    onValue: { onValue(axis, $0) },
                    onFocusChange: { onFocus(axis, $0) }
                )
                .frame(width: PositionFieldWidth)
                .padding(.leading, 6)
            }
            // The unit keeps its line; "in" in other languages is longer than the column.
            Text(unit)
                .foregroundStyle(theme.colors.textSide)
                .font(theme.typography.body13)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: UnitWidth, alignment: .leading)
                .padding(.leading, 6)
            if let reset {
                // An invisible button keeps the rows aligned, as the window does.
                ZStack {
                    if reset.visible {
                        OrcaIconButton(reset.icon, contentDescription: reset.description, onClick: reset.onClick, tint: nil)
                    }
                }
                .frame(width: ResetButtonSize, height: ResetButtonSize)
            }
        }
        .padding(.top, 6)
    }
}

private struct GizmoPanelFooter: View {
    let onDone: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Rectangle()
            .fill(theme.colors.canvasPanelSeparator)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        OrcaButton(PrepareStrings.gizmoDone, onClick: onDone, size: .compact)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// ImGui::BBLInputDouble with "%.2f": the value with two decimals, applied when
/// the input is done or loses focus. Text that is not a number is dropped.
/// [onFocusChange] hears it being edited and no longer (ImGui's active item),
/// as it leaves too.
///
/// iOS: the keyboard of numbers and punctuation, whose return key is Done: the
/// decimal pad has no minus sign and no return key.
struct PositionField: View {
    private let value: Double
    private let onValue: (Double) -> Void
    private let onFocusChange: (Bool) -> Void
    /// The ImGui format the field shows the value in.
    private let format: String
    /// remember(shown) { mutableStateOf(shown) }: what was typed over the value `shown`, nothing once the field shows another.
    @State private var edited: (shown: String, text: String)?
    @State private var focused = false
    @FocusState private var focus: Bool
    @Environment(\.orcaTheme) private var theme

    init(
        value: Double,
        onValue: @escaping (Double) -> Void,
        onFocusChange: @escaping (Bool) -> Void = { _ in },
        format: String = "%.2f"
    ) {
        self.value = value
        self.onValue = onValue
        self.onFocusChange = onFocusChange
        self.format = format
    }

    var body: some View {
        let shown = imguiFormat(format, value)
        // The small font of OrcaSlicer's gizmo windows keeps -9999.99 visible.
        OrcaTextField(text(shown), onValueChange: { edited = (shown, $0) }, textStyle: theme.typography.body12)
            .orcaNumberKeyboard(.numbersAndPunctuation)
            .submitLabel(.done)
            .onSubmit {
                apply(shown)
                focus = false
            }
            .focused($focus)
            .onChange(of: focus) {
                if !focus && text(shown) != shown { apply(shown) }
                if focus != focused {
                    focused = focus
                    onFocusChange(focus)
                }
            }
            // DisposableEffect(Unit) { onDispose { … } }
            .onDisappear { if focused { onFocusChange(false) } }
    }

    private func text(_ shown: String) -> String {
        if let edited, edited.shown == shown { edited.text } else { shown }
    }

    private func apply(_ shown: String) {
        let text = text(shown)
        if let parsed = text.replacingOccurrences(of: ",", with: ".").toDoubleOrNull(), parsed.isFinite, text != shown {
            onValue(parsed)
        }
        edited = nil
    }
}

private let AxisNames = ["X", "Y", "Z"]

// ColorRGBA::X(), Y(), Z(), which the move window uses for the axis names.
private let AxisColors = [
    Color(red: 255 / 255.0, green: 60 / 255.0, blue: 91 / 255.0),
    Color(red: 100 / 255.0, green: 200 / 255.0, blue: 24 / 255.0),
    Color(red: 47 / 255.0, green: 136 / 255.0, blue: 233 / 255.0),
]
private let CanvasMargin: CGFloat = 12

/// The navigator and the FPS overlay stand under the toolbar, which takes the top 12 dp and its own height.
private let CanvasNavigatorTop: CGFloat = 62

/// The variable layer height bar is left out where the controls leave it less room than this.
private let LayerBarMinHeight: CGFloat = 120

// A gizmo window fits a phone: label, three fields, unit, and reset button in 360 dp.
private let PositionLabelWidth: CGFloat = 64

/// The width a column of [captions] needs so that none breaks inside a word:
/// the widest word among them, and at least [minimum]; a caption still wraps
/// between its words.
///
/// iOS: SwiftUI measures a text by laying it out, so the words are laid out
/// unseen behind the window that asks, which hears the widest; the window
/// takes it or its minimum, the larger.
private struct CaptionWidth: View {
    let captions: [String]
    let font: Font
    let onWidth: (CGFloat) -> Void

    var body: some View {
        let words = captions.flatMap { $0.components(separatedBy: " ") }
        ZStack(alignment: .topLeading) {
            ForEach(words.indices, id: \.self) { index in
                Text(words[index])
                    .font(font)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .fixedSize()
        .hidden()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { onWidth($0) }
    }
}
private let RotationLabelWidth: CGFloat = 76
let PositionFieldWidth: CGFloat = 60
private let UnitWidth: CGFloat = 24
private let ResetButtonSize: CGFloat = 28

private let previewArrangeActions = ArrangeActions(toggle: {}, change: { _ in }, reset: {}, arrange: {})
private let previewRotationActions = RotationActions(rotateBy: { _, _ in }, setRotation: { _, _ in }, reset: {}, resetToZero: {})
private let previewScaleActions = ScaleActions(setScale: { _, _ in }, setSize: { _, _ in }, setUniform: { _ in }, reset: {})

private let previewInspection = ModelInspection(
    facetCount: 12,
    dimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0),
    boxCenter: Vector3(x: 0.0, y: 0.0, z: 10.0),
    mesh: ScenePath("preview.mesh"),
    placement: Transform3(columns: (0..<16).map { $0 % 5 == 0 ? 1.0 : 0.0 }),
    fit: .inside,
    boundingSphere: BoundingSphere(center: Vector3(x: 0.0, y: 0.0, z: 10.0), radius: 17.32),
    rotationDegrees: Vector3(x: 0.0, y: 0.0, z: 0.0),
    unscaledDimensions: ModelDimensions(widthMillimeters: 20.0, depthMillimeters: 20.0, heightMillimeters: 20.0)
)

private let previewState = PrepareUiState(
    plate: nil,
    importing: false,
    sceneObjects: [.calibrationCube(PlateObject.CalibrationCube(instances: [PlateInstance(inspection: previewInspection)]))],
    selectedObject: nil,
    gizmo: nil,
    flatteningPlanes: [],
    arrangeOptionsOpen: false,
    arrangeSettings: ArrangeSettings(),
    selectedPosition: nil,
    selectedRotation: nil,
    canResetRotation: false,
    canResetRotationToZero: false,
    selectedScale: nil,
    selectedSize: nil,
    uniformScale: true,
    objectClashed: false,
    slicing: PlateSlicing(
        jobId: SliceJobId("preview"),
        progress: SliceProgress(jobId: SliceJobId("preview"), fraction: 0.45, stage: .slicing, detail: "Generating infill toolpath")
    ),
    problem: nil,
    canEditPlate: false,
    canSlice: false
)

@MainActor
private func preparePreview(_ state: PrepareUiState, _ layout: OrcaWindowLayout) -> PrepareScreen {
    PrepareScreen(
        state: state,
        layout: layout,
        onAddModel: {},
        onAddCalibrationCube: {},
        onSelectObject: { _ in },
        onMoveWipeTower: { _, _ in },
        onTogglePainting: { _ in },
        paintingActions: PaintingActions.none,
        onPlaceObject: { _, _, _ in },
        onPlaceObjects: { _, _ in },
        onSetAutoDrop: { _, _ in },
        onDeleteObject: { _ in },
        objectMenuActions: PrepareObjectMenuActions.none,
        onPaste: {},
        onToggleGizmo: { _ in },
        onCloseGizmo: {},
        onSetPosition: { _, _ in },
        onAutoOrient: {},
        onAddInstance: {},
        onRemoveInstance: {},
        arrangeActions: previewArrangeActions,
        rotationActions: previewRotationActions,
        scaleActions: previewScaleActions,
        onSlice: {},
        onCancelSlicing: {},
        onDismissProblem: {}
    )
}

#Preview("Compact", traits: .fixedLayout(width: 400, height: 800)) {
    preparePreview(previewState, .compact)
        .orcinusTheme(darkTheme: false)
}

#Preview("Compact dark", traits: .fixedLayout(width: 400, height: 800)) {
    preparePreview(previewState, .compact)
        .orcinusTheme(darkTheme: true)
}

#Preview("Expanded", traits: .fixedLayout(width: 1000, height: 640)) {
    var state = previewState
    state.slicing = nil
    state.selectedObject = 0
    state.gizmo = .move
    state.selectedPosition = ObjectPosition(x: 175.0, y: 175.0, z: 10.0)
    state.canEditPlate = true
    state.canSlice = true
    return preparePreview(state, .expanded)
        .orcinusTheme(darkTheme: false)
}

/// GLCanvas3D::m_sidebar_field of the window of [field]'s gizmo while it shows,
/// with the reference system of the window's coordinates: the move window's
/// object coordinates, the scale window's of a volume (part coordinates its
/// own) or of a copy, none for the rotation window's world coordinates.
private func sidebarHintOf(_ state: PrepareUiState, _ field: SidebarField, _ axis: Int) -> SidebarHint? {
    switch field {
    case .position:
        return state.gizmo == .move ? SidebarHint(field: field, axis: axis, reference: state.moveFrame) : nil
    case .rotation, .absoluteRotation:
        return state.gizmo == .rotate ? SidebarHint(field: field, axis: axis) : nil
    case .scale, .size:
        let reference = if state.selectedVolume != nil {
            state.scaleCoordinates != .world ? state.volumeScale?.reference : nil
        } else {
            state.moveFrame
        }
        return state.gizmo == .scale
            ? SidebarHint(field: field, axis: axis, reference: reference, local: state.scaleCoordinates == .local, uniformScale: state.uniformScale)
            : nil
    }
}

/// GLCanvas3D::_render_sequential_clearance(): with no tool open, or the move,
/// rotation or scale tool (can_sequential_clearance_show_in_gizmo()).
private func clearanceShown(_ state: PrepareUiState) -> Bool {
    !state.toolOpen || state.gizmo == .move || state.gizmo == .rotate || state.gizmo == .scale
}

/// GLCanvas3D::Labels::render(): the copies of the current plate, each named
/// after its object, with its number when the object has several, and its
/// place in the print order while the plate prints by object; none while a
/// gizmo runs.
private func objectLabels(_ state: PrepareUiState, _ catalog: OrcaCatalog) -> LinkedHashMap<Int, PlateLabel> {
    // GLGizmosManager::is_running(): any tool.
    if state.toolOpen { return [:] }
    let sequence = catalog.translate("Sequence")
    return LinkedHashMap(state.currentPlateCopies.map { index in
        let copy = state.sceneCopies[index]
        let copies = copy.plateObject.instances.count
        return (
            index,
            PlateLabel(
                name: copy.plateObject.displayName() + (copies > 1 ? " (\(copy.id.instance + 1))" : ""),
                printOrder: state.printSequence.getOrNull(index).flatMap { $0 >= 0 ? "\(sequence)#: \($0)" : nil }
            )
        )
    })
}

/// The text or SVG [volume] the tool is open on as the canvas drags it: a part,
/// drawn by its own mesh in its placement, or the object's own mesh, which the
/// scene draws from each copy's mesh in place; null before the engine
/// described it.
private func embossDragOf(_ volume: ObjectPartId, _ described: EmbossVolume?, keepUp: Bool, _ copies: [SceneCopy]) -> TextDragView? {
    guard let described else { return nil }
    guard let plateObject = copies.first(where: { $0.id.mesh == volume.mesh })?.plateObject else { return nil }
    if volume.index == 0 {
        let frame: Transform3? = if case .importedModel(let model) = plateObject { model.frame } else { nil }
        return TextDragView(
            keys: Set(plateObject.instances.map { $0.inspection.mesh.value }),
            placement: frame ?? Transform3.identity,
            sceneFrame: Transform3.identity,
            fix: described.fix,
            onlyPart: described.onlyPart,
            keepUp: keepUp
        )
    }
    guard let part = plateObject.parts.getOrNull(volume.index - 1) else { return nil }
    return TextDragView(keys: [part.mesh.value], placement: part.placement, sceneFrame: part.placement, fix: described.fix, onlyPart: described.onlyPart, keepUp: keepUp)
}

/// render_points(): the ears of the copy the brim ears tool is open on, in
/// the world, with the ear the finger would place; null once the copy is gone.
private func brimEarsViewOf(_ state: PrepareUiState, _ mode: BrimEarsMode) -> BrimEarsView? {
    guard let copy = state.sceneCopies.first(where: { $0.id == mode.copy }) else { return nil }
    let placement = copy.instance.inspection.placement.columns
    func world(_ point: Vector3) -> Vector3 {
        Vector3(
            x: placement[0] * point.x + placement[4] * point.y + placement[8] * point.z + placement[12],
            y: placement[1] * point.x + placement[5] * point.y + placement[9] * point.z + placement[13],
            z: placement[2] * point.x + placement[6] * point.y + placement[10] * point.z + placement[14]
        )
    }
    let points = mode.draft ?? copy.plateObject.brimPoints
    return BrimEarsView(
        copy: mode.copy,
        ears: points.enumerated().map { index, point in
            let shown: BrimEarState = if index == mode.held {
                .held
            } else if mode.selected.contains(index) {
                .selected
            } else if mode.invalid.contains(index) {
                .error
            } else {
                .normal
            }
            return BrimEarView(center: world(point.position), radius: point.radius, state: shown)
        },
        hover: mode.hover.map { point in BrimEarView(center: world(point), radius: mode.headRadius ?? 0.0, state: .hover) },
        section: state.paintSection
    )
}

/// GLGizmoMmuSegmentation::EXTRUDERS_LIMIT: the filaments the colour painting tool offers.
private let mmuExtrudersLimit = 16

// MARK: - iOS

/// iOS: the launchers of the page's document pickers (rememberLauncherForActivityResult),
/// as the page's fileImporter opens them: the types each contract asks for.
private enum DocumentLauncher {
    case modelPicker
    case zipPicker
    case selectionExportFolder
    case selectionReplacementFolder
    case plateReplacementFolder
    case replacementFolder
    case volumePicker
    case replacement
    case svgPicker

    /// OpenDocument's MIME types ("*/*" for any document), or OpenDocumentTree's folder.
    var contentTypes: [UTType] {
        switch self {
        case .modelPicker, .volumePicker, .replacement: [.item]
        case .zipPicker: [UTType(mimeType: zipMimeType) ?? .zip]
        case .selectionExportFolder, .selectionReplacementFolder, .plateReplacementFolder, .replacementFolder: [.folder]
        case .svgPicker: [UTType(mimeType: svgMimeType) ?? .svg]
        }
    }

    /// OpenMultipleDocuments: several documents at once.
    var multiple: Bool { self == .modelPicker || self == .volumePicker }
}

/// iOS: the CreateDocument launchers of the page as its fileExporter opens
/// them: the name each suggests, and the type of its MIME type.
private enum DocumentCreator {
    case meshExport(String)
    case selectionExport(String)
    case svgSaver(String)

    var name: String {
        switch self {
        case .meshExport(let name), .selectionExport(let name), .svgSaver(let name): name
        }
    }

    var contentType: UTType {
        switch self {
        case .meshExport, .selectionExport: UTType(mimeType: meshMimeType) ?? .data
        case .svgSaver: UTType(mimeType: svgMimeType) ?? .svg
        }
    }
}

/// iOS: the document CreateDocument makes. iOS's exporter writes this empty
/// file where the user picks, and the export writes the real one into it in
/// place (the storage adapter's AppDocumentExport).
private struct PlaceholderDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    static var writableContentTypes: [UTType] { [.data, UTType(mimeType: svgMimeType) ?? .svg] }

    init() {}

    init(configuration: ReadConfiguration) throws {}

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data())
    }
}

/// R.drawable.selection_mode: the selection mode of the canvas, a dashed
/// rectangle and a pointer in the ORCA colour (Resources/PrepareIcons.xcassets).
private let selectionModeIcon = "selection_mode"

/// OrcaCanvasTool of a drawable of the module's own, which the design system's
/// OrcaIconName does not name, drawn as OrcaCanvasTool draws its icons: in one
/// colour, and in its own colours while `selected`.
private struct ModuleCanvasTool: View {
    let image: Image
    let contentDescription: String
    let onClick: () -> Void
    var enabled: Bool = true
    var selected: Bool = false
    /// The tool stands in an OrcaFittedCanvasToolbar, which gives it its size.
    var fitted: Bool = false
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let tint: Color? = if !enabled { colors.textDisabledOnBox } else if selected { nil } else { colors.onCanvasPanel }
        Button(action: onClick) {
            if fitted {
                OrcaIconView(image: image, tint: tint, size: theme.dimensions.iconLarge)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .indication(in: Circle())
            } else {
                OrcaIconView(image: image, tint: tint, size: theme.dimensions.iconLarge)
                    .frame(width: 40, height: 40)
                    .indication(in: Circle())
                    .orcaMinimumTouchTarget()
            }
        }
        .buttonStyle(.orcaPlain)
        .disabled(!enabled)
        .accessibilityLabel(contentDescription)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The navigator and the canvas's buttons at the top right corner: in a row on
/// a wide canvas, the buttons first and the navigator at the corner, and in a
/// column on a phone, the navigator over the buttons, centred. Kotlin calls a
/// Row or a Column of the two; one layout of both keeps the two views as the
/// window changes, so the navigator's place is not given up for a moment and
/// an open menu of the buttons stays. The Preview page has the same.
private struct NavigatorStack: Layout {
    let row: Bool
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let gaps = spacing * CGFloat(max(sizes.count - 1, 0))
        return row
            ? CGSize(width: sizes.reduce(0) { $0 + $1.width } + gaps, height: sizes.map(\.height).max() ?? 0)
            : CGSize(width: sizes.map(\.width).max() ?? 0, height: sizes.reduce(0) { $0 + $1.height } + gaps)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var at = row ? bounds.minX : bounds.minY
        // The row has the buttons first, the navigator at the corner.
        for subview in row ? Array(subviews.reversed()) : Array(subviews) {
            let size = subview.sizeThatFits(.unspecified)
            if row {
                subview.place(at: CGPoint(x: at, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(size))
                at += size.width + spacing
            } else {
                subview.place(at: CGPoint(x: bounds.midX, y: at), anchor: .top, proposal: ProposedViewSize(size))
                at += size.height + spacing
            }
        }
    }
}

/// OrcaFilamentSlot(number, color, Modifier.size(36.dp).border(…).clickable { … })
/// of the painting window: the slot as large as a finger, its colour all
/// over it as Compose's size stretches the slot, ringed in the accent colour
/// while `chosen`.
private struct FilamentSwatch: View {
    let number: Int
    let color: Color
    let chosen: Bool
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Button(action: onClick) {
            OrcaFilamentSlot(number, color: color)
                .frame(width: 36, height: 36)
                .background(color)
                .overlay(Rectangle().strokeBorder(chosen ? theme.colors.accent : theme.colors.border, lineWidth: chosen ? 2 : 1))
        }
        .buttonStyle(.clickable)
    }
}

extension SelectionMenuState {
    /// copy(filaments = …)
    fileprivate func withFilaments(_ filaments: [MenuFilament]) -> SelectionMenuState {
        var copy = self
        copy.filaments = filaments
        return copy
    }
}

/// Color(red, green, blue, alpha) of a filament's colour.
private func rgbaColor(_ color: ColorRgba) -> Color {
    Color(.sRGB, red: Double(color.red), green: Double(color.green), blue: Double(color.blue), opacity: Double(color.alpha))
}

/// IntOffset(x.roundToInt(), y.roundToInt()): a position in whole pixels.
private func intOffset(_ position: CGPoint) -> CGPoint {
    CGPoint(x: Double(position.x).roundToInt(), y: Double(position.y).roundToInt())
}

/// LocalInspectionMode: Xcode's previews draw the page.
private var isRunningForPreviews: Bool {
    ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
}

/// LocalConfiguration's screenHeightDp: the height of the window the app shows
/// in without the system's bars, in points; unbounded without a window.
@MainActor
private func screenHeightDp() -> CGFloat {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first else { return .infinity }
    return window.bounds.height - window.safeAreaInsets.top - window.safeAreaInsets.bottom
}

/// String.format(textLocale(), "%.<decimals>f", value): Java's digits, as
/// formatFixed() writes them, with the locale's decimal separator.
private func localizedFixed(_ value: Double, _ decimals: Int, _ locale: Locale) -> String {
    formatFixed(value, decimals).replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
}

/// String.format(Locale.ROOT, format, value) of an ImGui format: "%.<n>f" as
/// Java writes it (formatFixed()), another as printf does.
private func imguiFormat(_ format: String, _ value: Double) -> String {
    if let match = format.wholeMatch(of: /%\.([0-9]+)f/), let decimals = Int(match.1) {
        return formatFixed(value, decimals)
    }
    return String(format: format, locale: Locale(identifier: "en_US_POSIX"), value)
}

/// Kotlin's trimEnd(char): the text without the `character`s it ends with.
private func trimEnd(_ text: String, _ character: Character) -> String {
    var trimmed = Substring(text)
    while trimmed.last == character { trimmed = trimmed.dropLast() }
    return String(trimmed)
}
