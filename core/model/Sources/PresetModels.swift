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
    /// project_config's filament_multi_colour as it is: the colours of every
    /// filament, space separated ("#RRGGBB" or "#RRGGBBAA").
    public var filamentMultiColors: [String]
    /// project_config's filament_colour_type as it is: "0" where a filament's colours fade, "1" where they stand apart.
    public var filamentColorTypes: [String]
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
    /// PresetBundle::num_physical_filaments(): the filaments of the plate that
    /// are real ones come first, as many as this; the mixed ones follow.
    public var physicalFilaments: Int
    /// The mixed filaments of the plate, as the sidebar lists them.
    public var mixedFilaments: [MixedFilamentSlot]
    /// An IDEX/IQEX printer (is_imex): the modes a plate can be set to, in the
    /// order the plate's mode icon cycles them, Primary first; empty for
    /// another printer.
    public var imexModes: [ImexModeChoice]
    /// imex_parallel_mode of the process preset, which a plate on Primary prints in.
    public var imexProcessMode: String
    /// effective_physical_extruder_map() of an IDEX/IQEX printer: the physical
    /// head of every nozzle slot, which a head's filament is resolved with
    /// (resolve_filament_for_head()); empty for another printer.
    public var imexPhysicalExtruderMap: [Int]
    /// Sidebar::priv::layout_printer(): the left and right cards of a Bambu Lab
    /// printer with two extruders, extruder 0 left; the one card of another
    /// printer whose nozzle has flow variants; none otherwise.
    public var extruderCards: [ExtruderCard]

    public init(
        selection: SlicingProfileSelection,
        setupRequired: Bool,
        printers: [PresetListItem],
        filaments: [PresetListItem],
        processes: [PresetListItem],
        tabPrinters: [PresetListItem] = [],
        tabFilaments: [PresetListItem] = [],
        filamentColors: [String] = [],
        filamentMultiColors: [String] = [],
        filamentColorTypes: [String] = [],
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
        pelletPrinter: Bool = false,
        physicalFilaments: Int = 0,
        mixedFilaments: [MixedFilamentSlot] = [],
        imexModes: [ImexModeChoice] = [],
        imexProcessMode: String = "",
        imexPhysicalExtruderMap: [Int] = [],
        extruderCards: [ExtruderCard] = []
    ) {
        self.selection = selection
        self.setupRequired = setupRequired
        self.printers = printers
        self.filaments = filaments
        self.processes = processes
        self.tabPrinters = tabPrinters
        self.tabFilaments = tabFilaments
        self.filamentColors = filamentColors
        self.filamentMultiColors = filamentMultiColors
        self.filamentColorTypes = filamentColorTypes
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
        self.physicalFilaments = physicalFilaments
        self.mixedFilaments = mixedFilaments
        self.imexModes = imexModes
        self.imexProcessMode = imexProcessMode
        self.imexPhysicalExtruderMap = imexPhysicalExtruderMap
        self.extruderCards = extruderCards
    }
}

/// An ExtruderGroup of the sidebar's printer section, as Sidebar::update_presets()
/// fills it for the selected printer.
public struct ExtruderCard: Hashable, Sendable {
    /// The extruder its combo boxes edit; -1 for the card of a printer that is not a dual one.
    public var extruder: Int
    /// Its title, an OrcaSlicer msgid: "Left Nozzle", "Right Nozzle", "Main Nozzle", "Nozzle" ...
    public var title: String
    /// combo_diameter of a dual card: the printer variants of the model with the extruder's own nozzle.
    public var diameters: [String]
    /// The one it selects, "" for none.
    public var diameter: String
    /// combo_flow: the nozzle volume types the extruder offers.
    public var flowTypes: [NozzleFlowType]
    /// The NozzleVolumeType project_config's nozzle_volume_type selects, -1 for none.
    public var flowType: Int
    /// The card shows combo_flow: the printer has flow variants.
    public var flowShown: Bool
    /// The AMS of four slots and of one slot installed on a dual card's extruder (AMSCountPopupWindow).
    public var ams4: Int
    public var ams1: Int

    public init(
        extruder: Int,
        title: String,
        diameters: [String] = [],
        diameter: String = "",
        flowTypes: [NozzleFlowType] = [],
        flowType: Int = -1,
        flowShown: Bool = false,
        ams4: Int = 0,
        ams1: Int = 0
    ) {
        self.extruder = extruder
        self.title = title
        self.diameters = diameters
        self.diameter = diameter
        self.flowTypes = flowTypes
        self.flowType = flowType
        self.flowShown = flowShown
        self.ams4 = ams4
        self.ams1 = ams1
    }
}

/// A nozzle volume type of combo_flow: its NozzleVolumeType value and label (an msgid).
public struct NozzleFlowType: Hashable, Sendable {
    public var value: Int
    public var label: String

    public init(value: Int, label: String) {
        self.value = value
        self.label = label
    }
}

/// A point of a mixed filament's gradient curve (GradientAnchor of
/// FilamentMixer.hpp): [x] the height from 0 to 1, [y] the first component's
/// share, between 0.1 and 0.9, and the tangents a user bent it to, NaN for the
/// ones the curve derives.
public struct GradientPoint: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var tangentIn: Double
    public var tangentOut: Double

    public init(x: Double, y: Double, tangentIn: Double = .nan, tangentOut: Double = .nan) {
        self.x = x
        self.y = y
        self.tangentIn = tangentIn
        self.tangentOut = tangentOut
    }

    // iOS: as Kotlin's data class compares its Doubles, with which a point
    // without tangents equals itself.
    public static func == (a: GradientPoint, b: GradientPoint) -> Bool { a.bits == b.bits }

    public func hash(into hasher: inout Hasher) { hasher.combine(bits) }

    private var bits: [UInt64] { [x, y, tangentIn, tangentOut].map(kotlinBits) }
}

/// MixedFilamentResult of OrcaSlicer's MixedFilamentDialog: two or three
/// physical filaments printed in alternating sublayers.
public struct MixedFilament: Hashable, Sendable {
    /// The physical filaments, numbered from 1; 0 for a component not chosen yet.
    public var components: [Int]
    /// The share of each, in percent, summing to 100.
    public var ratios: [Int]
    /// A blend that changes with the height (two components only).
    public var gradient: Bool
    /// 0: from the first component's 90 % at the bottom to 10 % at the top; 1: the other way.
    public var gradientDirection: Int
    /// The gradient runs over each part's own height rather than the plate's.
    public var perPartGradient: Bool
    /// A custom curve of the first component's share over the height; empty for the straight line.
    public var gradientCurve: [GradientPoint]

    public init(
        components: [Int],
        ratios: [Int],
        gradient: Bool = false,
        gradientDirection: Int = 0,
        perPartGradient: Bool = false,
        gradientCurve: [GradientPoint] = []
    ) {
        self.components = components
        self.ratios = ratios
        self.gradient = gradient
        self.gradientDirection = gradientDirection
        self.perPartGradient = perPartGradient
        self.gradientCurve = gradientCurve
    }
}

/// A mixed filament of the plate, as Sidebar::update_mixed_filament_list() shows it.
public struct MixedFilamentSlot: Hashable, Sendable {
    /// Its slot among all filaments of the plate, from 0.
    public var slot: Int
    public var mix: MixedFilament
    /// A component was deleted or is of another type than the others.
    public var broken: Bool
    /// The colours of a gradient from the bottom up; empty for one blend.
    public var ramp: [String]

    public init(slot: Int, mix: MixedFilament, broken: Bool = false, ramp: [String] = []) {
        self.slot = slot
        self.mix = mix
        self.broken = broken
        self.ramp = ramp
    }
}

/// A blend MixedFilamentDialog's "Mixing Recommendations" offer.
public struct MixedFilamentRecommendation: Hashable, Sendable {
    public var components: [Int]
    public var ratios: [Int]
    public var color: String
    /// The components' names joined by " + ".
    public var names: String

    public init(components: [Int], ratios: [Int], color: String, names: String) {
        self.components = components
        self.ratios = ratios
        self.color = color
        self.names = names
    }
}

/// What MixedFilamentDialog shows for a mix as it is edited.
public struct MixedFilamentPreview: Hashable, Sendable {
    /// The blended colour, "#RRGGBB".
    public var color: String
    /// A two-colour gradient's colours from the bottom up.
    public var ramp: [String]
    /// A component is not chosen yet: OK waits for it.
    public var hasUnselected: Bool
    /// With components of several types, the components ([mismatchedSlots]) of each type.
    public var mismatchedTypes: [String]
    public var mismatchedSlots: [[Int]]
    public var recommendations: [MixedFilamentRecommendation]

    public init(
        color: String,
        ramp: [String] = [],
        hasUnselected: Bool = false,
        mismatchedTypes: [String] = [],
        mismatchedSlots: [[Int]] = [],
        recommendations: [MixedFilamentRecommendation] = []
    ) {
        self.color = color
        self.ramp = ramp
        self.hasUnselected = hasUnselected
        self.mismatchedTypes = mismatchedTypes
        self.mismatchedSlots = mismatchedSlots
        self.recommendations = recommendations
    }

    /// update_ok_button_state()
    public var canConfirm: Bool { !hasUnselected && mismatchedTypes.count <= 1 }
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
    /// ([PresetChangeAnswer]).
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
        /// extruder variants: the ids of the changes Transfer leaves behind,
        /// the values of the variants. It warns "Use Modified Value" when one
        /// of them is ticked.
        public var transferDropped: [String]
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
            transferDropped: [String] = [],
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
            self.transferDropped = transferDropped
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

    /// The diameters the left and right cards of a Bambu Lab printer with two
    /// extruders show (Sidebar::priv::switch_diameter(false)): equal ones
    /// select the printer of that variant, different ones go into the edited
    /// printer's nozzle_diameter as an unsaved change.
    case extruderDiameters(ExtruderDiameters)
    public struct ExtruderDiameters: Hashable, Sendable {
        public var diameters: [String]

        public init(diameters: [String]) {
            self.diameters = diameters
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
