// Port of :core:model PresetModels.kt of the Android version.

/// The sections of OrcaSlicer's preset combo boxes.
public enum PresetGroup: Hashable, Sendable, CaseIterable {
    /// "User presets"
    case user

    /// "Bundle presets": presets of a subscribed preset bundle.
    case bundle

    /// "System presets"
    case system

    /// "Project-inside presets": the presets an opened project brought.
    case project

    /// "Unsupported presets": incompatible with the printer; listed, not selectable.
    case unsupported
}

/// An entry of a preset combo box of OrcaSlicer's sidebar, in the combo box's order.
public struct PresetListItem: Hashable, Sendable {
    /// What choosing the entry selects: the preset name, or for a system printer its printer model.
    public var name: String
    /// The text the combo box shows.
    public var label: String
    public var group: PresetGroup
    /// The submenu: the vendor of a system filament, the bundle of a bundle preset; empty for none.
    public var subgroup: String
    public var selected: Bool
    /// The submenu is one of OrcaSlicer's msgids ("Custom", "Unspecified", "Project", "Unsupported").
    public var subgroupMsgid: Bool
    /// PresetComboBox::get_bmp(preset): the default colour of a filament
    /// ("#RRGGBB"), whose square the entry shows; empty for none.
    public var color: String

    public init(
        name: String,
        label: String,
        group: PresetGroup,
        subgroup: String,
        selected: Bool,
        subgroupMsgid: Bool = false,
        color: String = ""
    ) {
        self.name = name
        self.label = label
        self.group = group
        self.subgroup = subgroup
        self.selected = selected
        self.subgroupMsgid = subgroupMsgid
        self.color = color
    }
}

/// The presets OrcaSlicer's sidebar offers, for the selection its app configuration remembers.
public struct Presets: Hashable, Sendable {
    /// The selected printer, first filament, and process.
    public var selection: SlicingProfileSelection
    /// OrcaSlicer would run its Setup Wizard: nothing was set up yet, or only default printers are installed.
    public var setupRequired: Bool
    public var printers: [PresetListItem]
    public var filaments: [PresetListItem]
    public var processes: [PresetListItem]
    /// TabPresetComboBox::update() of the printer and filament tabs: every
    /// visible preset by its own name, without the sidebar's printer models.
    public var tabPrinters: [PresetListItem]
    public var tabFilaments: [PresetListItem]
    /// project_config's filament_colour: the colour of every filament of the plate, "#RRGGBB".
    public var filamentColors: [String]
    /// filament_type of every filament of the plate ("PLA", "PETG" ...), in the same order.
    public var filamentTypes: [String]
    /// DynamicPrintConfig::get_filament_type()'s displayed type of every filament ("Sup.PLA" for a support PLA).
    public var filamentDisplayTypes: [String]
    /// The nozzle diameters of the selected printer model, "0.4".
    public var nozzleDiameters: [String]
    /// The nozzle diameter of the selected printer.
    public var nozzleDiameter: String
    /// The plate types the selected printer model supports (curr_bed_type), as
    /// the sidebar's plate type combo box and PlateSettingsDialog list them.
    public var bedTypes: [BedTypeChoice]
    /// The plate type the project prints on (project_config's curr_bed_type), one of [bedTypes]' values.
    public var bedType: String
    /// The sidebar chooses the plate type: a Bambu Lab printer, or one that supports several (support_multi_bed_types).
    public var bedTypeSelectable: Bool
    /// PlateSettingsDialog chooses a plate's own type: a Bambu Lab printer.
    public var plateBedTypeSelectable: Bool
    /// Sidebar::should_show_SEMM_buttons(): one extruder printing several
    /// materials, or a Bambu Lab printer, whose sidebar adds filaments, and
    /// with several takes them away, merges them and edits their flushing
    /// volumes; another printer's filaments stay as many as its extruders.
    public var multiMaterialButtons: Bool
    /// printer_structure is i3: the arrangement aligns to the Y axis (Sidebar::update_presets()).
    public var i3Structure: Bool
    /// The process preset prints by object (GUI_App::global_print_sequence()), which picks the arrange settings.
    public var sequentialPrint: Bool
    /// The printer's min_layer_height of each extruder, which get_min_layer_height() of the object list reads.
    public var minLayerHeights: [Double]
    /// Sidebar::update_printer_thumbnail(): the cover picture of the printer's model; empty for the placeholder.
    public var printerCover: String
    /// label_nozzle_type: the nozzle type of the first extruder ("Hardened Steel" ...), "-" for none known.
    public var nozzleType: String
    /// PresetBundle::get_printer_extruder_count()
    public var extruderCount: Int
    /// pellet_modded_printer: the printer prints pellets, which the filament section is titled after.
    public var pelletPrinter: Bool

    public init(
        selection: SlicingProfileSelection,
        setupRequired: Bool,
        printers: [PresetListItem],
        filaments: [PresetListItem],
        processes: [PresetListItem],
        tabPrinters: [PresetListItem] = [],
        tabFilaments: [PresetListItem] = [],
        filamentColors: [String] = [],
        filamentTypes: [String] = [],
        filamentDisplayTypes: [String] = [],
        nozzleDiameters: [String],
        nozzleDiameter: String,
        bedTypes: [BedTypeChoice] = [],
        bedType: String = "",
        bedTypeSelectable: Bool = false,
        plateBedTypeSelectable: Bool = false,
        multiMaterialButtons: Bool = false,
        i3Structure: Bool = false,
        sequentialPrint: Bool = false,
        minLayerHeights: [Double] = [],
        printerCover: String = "",
        nozzleType: String = "",
        extruderCount: Int = 1,
        pelletPrinter: Bool = false
    ) {
        self.selection = selection
        self.setupRequired = setupRequired
        self.printers = printers
        self.filaments = filaments
        self.processes = processes
        self.tabPrinters = tabPrinters
        self.tabFilaments = tabFilaments
        self.filamentColors = filamentColors
        self.filamentTypes = filamentTypes
        self.filamentDisplayTypes = filamentDisplayTypes
        self.nozzleDiameters = nozzleDiameters
        self.nozzleDiameter = nozzleDiameter
        self.bedTypes = bedTypes
        self.bedType = bedType
        self.bedTypeSelectable = bedTypeSelectable
        self.plateBedTypeSelectable = plateBedTypeSelectable
        self.multiMaterialButtons = multiMaterialButtons
        self.i3Structure = i3Structure
        self.sequentialPrint = sequentialPrint
        self.minLayerHeights = minLayerHeights
        self.printerCover = printerCover
        self.nozzleType = nozzleType
        self.extruderCount = extruderCount
        self.pelletPrinter = pelletPrinter
    }
}

/// A plate type: curr_bed_type's [value] and OrcaSlicer's [label] for it.
public struct BedTypeChoice: Hashable, Sendable {
    public var value: String
    public var label: String

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

/// A preset a settings tab edits with unsaved changes, as OrcaSlicer's
/// UnsavedChangesDialog lists it when a project is created or another one is
/// loaded. A preset that [canOverwrite] is saved under its own [name]; any
/// other is saved under a name the user gives, which the dialog suggests as
/// [saveName].
public struct DirtyPreset: Hashable, Sendable {
    public var kind: PresetKind
    public var name: String
    public var canOverwrite: Bool
    public var saveName: String
    public var saveNameCopySuffix: Bool
    public var changes: [PresetChange]

    public init(
        kind: PresetKind,
        name: String,
        canOverwrite: Bool,
        saveName: String,
        saveNameCopySuffix: Bool,
        changes: [PresetChange]
    ) {
        self.kind = kind
        self.name = name
        self.canOverwrite = canOverwrite
        self.saveName = saveName
        self.saveNameCopySuffix = saveNameCopySuffix
        self.changes = changes
    }
}

public enum DirtyPresetsOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var presets: [DirtyPreset]

        public init(presets: [DirtyPreset]) {
            self.presets = presets
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

public enum PresetsOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var presets: Presets

        public init(presets: Presets) {
            self.presets = presets
        }
    }

    /// Nothing was selected: the edited preset of [kind], [presetName], has
    /// unsaved changes. The app asks what happens to them and selects again
    /// with the answers to this question and the ones before it
    /// ([PresetChangeAction]).
    case unsavedChanges(UnsavedChanges)
    public struct UnsavedChanges: Hashable, Sendable {
        public var presets: Presets
        public var kind: PresetKind
        public var changes: [PresetChange]
        public var canTransfer: Bool
        /// The name the dialog's Save button suggests.
        public var saveName: String
        public var saveNameCopySuffix: Bool
        /// Save keeps the preset's own name, [saveName], without asking one.
        public var saveCanOverwrite: Bool
        public var presetName: String
        /// The preset depends on the printer that is left for one of other
        /// extruder variants: Transfer warns "Use Modified Value" and leaves
        /// the values of the variants behind.
        public var transferDropsVariants: Bool
        /// Cancel goes on with the selection: the preset depends on the selected one, which keeps it.
        public var cancelSelects: Bool

        public init(
            presets: Presets,
            kind: PresetKind,
            changes: [PresetChange],
            canTransfer: Bool,
            saveName: String,
            saveNameCopySuffix: Bool,
            saveCanOverwrite: Bool = false,
            presetName: String = "",
            transferDropsVariants: Bool = false,
            cancelSelects: Bool = false
        ) {
            self.presets = presets
            self.kind = kind
            self.changes = changes
            self.canTransfer = canTransfer
            self.saveName = saveName
            self.saveNameCopySuffix = saveNameCopySuffix
            self.saveCanOverwrite = saveCanOverwrite
            self.presetName = presetName
            self.transferDropsVariants = transferDropsVariants
            self.cancelSelects = cancelSelects
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// What a choice in OrcaSlicer's sidebar selects.
public enum PresetChoice: Hashable, Sendable {
    /// A printer preset; the process and filament the printer used last come with it.
    case printer(Printer)
    public struct Printer: Hashable, Sendable {
        public var preset: ProfileId

        public init(preset: ProfileId) {
            self.preset = preset
        }
    }

    /// A system printer model, with the nozzle of the selected printer when it has one.
    case printerModel(PrinterModel)
    public struct PrinterModel: Hashable, Sendable {
        public var model: String

        public init(model: String) {
            self.model = model
        }
    }

    /// Another nozzle diameter of the selected printer model.
    case nozzleDiameter(NozzleDiameter)
    public struct NozzleDiameter: Hashable, Sendable {
        public var diameter: String

        public init(diameter: String) {
            self.diameter = diameter
        }
    }

    /// A filament preset as the filament tab selects it: the slot it edits takes it, or the only one.
    case filament(Filament)
    public struct Filament: Hashable, Sendable {
        public var preset: ProfileId

        public init(preset: ProfileId) {
            self.preset = preset
        }
    }

    case process(Process)
    public struct Process: Hashable, Sendable {
        public var preset: ProfileId

        public init(preset: ProfileId) {
            self.preset = preset
        }
    }

    /// The preset of the only filament, chosen in the combo box of its slot: the
    /// slot takes the preset's colour, then the filament tab selects it.
    case slotFilament(SlotFilament)
    public struct SlotFilament: Hashable, Sendable {
        public var preset: ProfileId

        public init(preset: ProfileId) {
            self.preset = preset
        }
    }

    /// The edit button of filament slot [slot] (Sidebar::edit_filament()): the
    /// filament tab selects the slot's preset and edits that slot.
    case editFilament(EditFilament)
    public struct EditFilament: Hashable, Sendable {
        public var slot: Int

        public init(slot: Int) {
            self.slot = slot
        }
    }
}

/// A printer model the Setup Wizard offers.
public struct SetupPrinterModel: Hashable, Sendable {
    /// The vendor bundle, for example "Creality".
    public var vendor: String
    /// The model id, for example "Creality K2 Plus".
    public var id: String
    public var name: String
    public var nozzleDiameters: [String]
    /// Filament presets the wizard selects with the model.
    public var defaultMaterials: [String]
    /// The model's picture in the engine's resources.
    public var cover: String
    /// The nozzle diameters already installed; empty for a model that is not.
    public var installedNozzles: [String]

    public init(
        vendor: String,
        id: String,
        name: String,
        nozzleDiameters: [String],
        defaultMaterials: [String],
        cover: String,
        installedNozzles: [String]
    ) {
        self.vendor = vendor
        self.id = id
        self.name = name
        self.nozzleDiameters = nozzleDiameters
        self.defaultMaterials = defaultMaterials
        self.cover = cover
        self.installedNozzles = installedNozzles
    }
}

public enum SetupPrintersOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var models: [SetupPrinterModel]

        public init(models: [SetupPrinterModel]) {
            self.models = models
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}

/// A filament preset the Setup Wizard offers for the printer models chosen on its printer page.
public struct SetupFilament: Hashable, Sendable {
    public var name: String
    public var vendor: String
    public var type: String
    /// Indices of the chosen printer models the filament is for; empty for every printer.
    public var models: [Int]
    /// Installed, or a default material of a chosen model.
    public var selected: Bool

    public init(
        name: String,
        vendor: String,
        type: String,
        models: [Int],
        selected: Bool
    ) {
        self.name = name
        self.vendor = vendor
        self.type = type
        self.models = models
        self.selected = selected
    }
}

public enum SetupFilamentsOutcome: Hashable, Sendable {
    case success(Success)
    public struct Success: Hashable, Sendable {
        public var filaments: [SetupFilament]

        public init(filaments: [SetupFilament]) {
            self.filaments = filaments
        }
    }

    case failure(Failure)
    public struct Failure: Hashable, Sendable {
        public var message: String

        public init(message: String) {
            self.message = message
        }
    }
}
