// Port of :core:ui plate/AddObjectItems.kt of the Android version.

import CoreDesignSystem
import CoreModel

/// The shapes of "Add Primitive" (MenuFactory::append_submenu_add_generic), in its order.
private let primitives = ["Cube", "Cylinder", "Sphere", "Cone", "Disc", "Torus"]

/// Add Primitive, Add Handy models and Add Models, which the canvas menu
/// (MenuFactory::default_menu) and the plate menu of the object list
/// (create_plate_menu) offer. A primitive is added with its translated name
/// (ObjectList::load_shape_object); text and SVG shapes come with the text and
/// SVG tools.
public struct AddObjectItems: OrcaMenuComponent {
    private let enabled: Bool
    private let addPrimitive: (_ shape: String, _ name: String) -> Void
    private let addHandyModel: (HandyModel) -> Void
    private let addModels: () -> Void
    private let addText: (() -> Void)?
    private let addSvg: (() -> Void)?
    private let catalog: OrcaCatalog

    public init(
        enabled: Bool,
        addPrimitive: @escaping (_ shape: String, _ name: String) -> Void,
        addHandyModel: @escaping (HandyModel) -> Void,
        addModels: @escaping () -> Void,
        /// append_menu_item_add_text() of the shapes' submenu: an object of a text; nil where the canvas places none.
        addText: (() -> Void)? = nil,
        /// append_menu_item_add_svg(): an object of an SVG; nil where the canvas places none.
        addSvg: (() -> Void)? = nil,
        catalog: OrcaCatalog
    ) {
        self.enabled = enabled
        self.addPrimitive = addPrimitive
        self.addHandyModel = addHandyModel
        self.addModels = addModels
        self.addText = addText
        self.addSvg = addSvg
        self.catalog = catalog
    }

    @OrcaMenuBuilder public var elements: [OrcaMenuElement] {
        OrcaSubmenu(catalog.translate("Add Primitive"), enabled: enabled) {
            for shape in primitives {
                let name = catalog.translate(shape)
                OrcaMenuItem(name, onClick: { addPrimitive(shape, name) }, enabled: enabled)
            }
            for (label, add) in [addText.map { ("Text", $0) }, addSvg.map { ("SVG", $0) }].compactMap({ $0 }) {
                OrcaMenuItem(catalog.translate(label), onClick: add, enabled: enabled)
            }
        }
        OrcaSubmenu(catalog.translate("Add Handy models"), enabled: enabled) {
            for model in HandyModel.allCases {
                OrcaMenuItem(catalog.translate(model.label), onClick: { addHandyModel(model) }, enabled: enabled)
            }
        }
        OrcaMenuItem(catalog.translate("Add Models"), onClick: addModels, enabled: enabled)
    }
}
