// Port of :feature:sidebar ObjectListSearch.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI

/// What picking a row of the object list does: each is the tap of that row.
enum ObjectListTarget: Hashable, Sendable {
    case plate(Plate)
    case outside
    /// An object's row, which picks its first copy.
    case object(Object)
    case connectors(Connectors)
    case part(Part)
    case layers(Layers)
    case range(Range)
    /// The "Instances" row of an object, which picks the object as its row does.
    case instances(Instances)
    case copy(Copy)

    struct Plate: Hashable, Sendable {
        var index: Int

        init(index: Int) {
            self.index = index
        }
    }

    struct Object: Hashable, Sendable {
        var copy: PlateInstanceId

        init(copy: PlateInstanceId) {
            self.copy = copy
        }
    }

    struct Connectors: Hashable, Sendable {
        var copy: PlateInstanceId

        init(copy: PlateInstanceId) {
            self.copy = copy
        }
    }

    struct Part: Hashable, Sendable {
        var id: ObjectPartId

        init(id: ObjectPartId) {
            self.id = id
        }
    }

    struct Layers: Hashable, Sendable {
        var mesh: ScenePath

        init(mesh: ScenePath) {
            self.mesh = mesh
        }
    }

    struct Range: Hashable, Sendable {
        var id: LayerRangeId

        init(id: LayerRangeId) {
            self.id = id
        }
    }

    struct Instances: Hashable, Sendable {
        var mesh: ScenePath

        init(mesh: ScenePath) {
            self.mesh = mesh
        }
    }

    struct Copy: Hashable, Sendable {
        var id: PlateInstanceId

        init(id: PlateInstanceId) {
            self.id = id
        }
    }
}

/// A row of the object list (an ObjectDataViewModelNode): what picks it, the name it shows, and the rows under it.
final class ObjectListNode: @unchecked Sendable {
    let target: ObjectListTarget
    let name: String
    let children: [ObjectListNode]

    init(target: ObjectListTarget, name: String, children: [ObjectListNode] = []) {
        self.target = target
        self.name = name
        self.children = children
    }
}

/// A row named after the rows it hangs under, as ObjectDataViewModel's assembly_name_list holds it.
struct ObjectListName: Hashable, Sendable {
    var target: ObjectListTarget
    var name: String

    init(target: ObjectListTarget, name: String) {
        self.target = target
        self.name = name
    }
}

/// A row the search found (search_found_list): its name, where the text stands
/// in it (the "<b>" marks SearchItem::OnPaint() draws bold), and the place of
/// the row among the list's rows. A match is Kotlin's IntRange of UTF-16
/// indices, its last index in it.
struct ObjectListFound: Hashable, Sendable {
    var target: ObjectListTarget
    var name: String
    var matches: [ClosedRange<Int>]
    var row: Int

    init(target: ObjectListTarget, name: String, matches: [ClosedRange<Int>], row: Int) {
        self.target = target
        self.name = name
        self.matches = matches
        self.row = row
    }
}

enum ObjectListSearch {
    /// ObjectDataViewModel::assembly_name(): every row of every plate in the
    /// list's order, a plate by its own name and any other row by the names of
    /// the rows it hangs under and its own, joined with ":".
    static func names(_ plates: [ObjectListNode]) -> [ObjectListName] {
        var names: [ObjectListName] = []
        func visit(_ node: ObjectListNode, _ name: String) {
            names.append(ObjectListName(target: node.target, name: name))
            node.children.forEach { visit($0, "\(name):\($0.name)") }
        }
        plates.forEach { visit($0, $0.name) }
        return names
    }

    /// ObjectDataViewModel::search_object(): the rows whose name holds `text`,
    /// whatever its case, with every place it stands in; no text finds every row.
    static func search(_ names: [ObjectListName], _ text: String) -> [ObjectListFound] {
        names.enumerated().compactMap { row, entry in
            if text.isEmpty { return ObjectListFound(target: entry.target, name: entry.name, matches: [], row: row) }
            let length = text.utf16.count
            var matches: [ClosedRange<Int>] = []
            var from = 0
            while true {
                let at = Compose.indexOfIgnoringCase(entry.name, text, from)
                if at < 0 { break }
                // at until at + text.length
                matches.append(at...(at + length - 1))
                from = at + length
            }
            return matches.isEmpty ? nil : ObjectListFound(target: entry.target, name: entry.name, matches: matches, row: row)
        }
    }
}

/// The rows [objectListItems] lists, in its order and with the names they show,
/// folded or not, as the search goes through them (every node of
/// ObjectDataViewModel; NEW_OBJECT_SETTING leaves no settings items).
///
/// iOS: `catalog` stands in for the composition, which Kotlin's orcaString() reads.
func objectListTree(_ state: SidebarUiState, catalog: OrcaCatalog) -> [ObjectListNode] {
    let plates = state.plates.map { plate in
        ObjectListNode(target: .plate(ObjectListTarget.Plate(index: plate.index)), name: plate.itemName(catalog: catalog), children: plate.objects.map { objectNode($0, catalog) })
    }
    return plates + [ObjectListNode(target: .outside, name: catalog.translate("Outside"), children: state.outsideObjects.map { objectNode($0, catalog) })]
}

private func objectNode(_ plateObject: PlateObject, _ catalog: OrcaCatalog) -> ObjectListNode {
    let mesh = plateObject.mesh
    let first = PlateInstanceId(mesh: mesh, instance: 0)
    var children: [ObjectListNode] = []
    if plateObject.isCut && plateObject.hasConnectors && !plateObject.parts.isEmpty {
        children.append(ObjectListNode(target: .connectors(ObjectListTarget.Connectors(copy: first)), name: catalog.translate("Cut connectors")))
    }
    if plateObject.listsVolumes() {
        for at in 0...plateObject.parts.count {
            guard let part = plateObject.volumeAt(at) else { continue }
            if plateObject.isCut && part.cutInfo.connector { continue }
            children.append(ObjectListNode(target: .part(ObjectListTarget.Part(id: ObjectPartId(mesh: mesh, index: at))), name: plateObject.volumeName(at: at)))
        }
    }
    if !plateObject.layerRanges.isEmpty {
        let ranges = plateObject.layerRanges.enumerated().map { at, range in
            ObjectListNode(target: .range(ObjectListTarget.Range(id: LayerRangeId(mesh: mesh, index: at))), name: SidebarStrings.objectLayerRange(range.bottom, range.top))
        }
        children.append(ObjectListNode(target: .layers(ObjectListTarget.Layers(mesh: mesh)), name: catalog.translate("Layers"), children: ranges))
    }
    if plateObject.instances.count > 1 {
        let copies = plateObject.instances.indices.map { index in
            ObjectListNode(target: .copy(ObjectListTarget.Copy(id: PlateInstanceId(mesh: mesh, instance: index))), name: SidebarStrings.objectInstanceName(index + 1))
        }
        children.append(ObjectListNode(target: .instances(ObjectListTarget.Instances(mesh: mesh)), name: SidebarStrings.objectInstances, children: copies))
    }
    return ObjectListNode(target: .object(ObjectListTarget.Object(copy: first)), name: plateObject.displayName(), children: children)
}

extension ObjectListActions {
    /// Sidebar::jump_to_object(): ObjectList::selected_object() selects the row alone, as a tap on it does.
    func jumpTo(_ target: ObjectListTarget) {
        switch target {
        case .plate(let plate): selectPlate(plate.index)
        case .outside: break
        case .object(let object): select(object.copy, false)
        case .connectors(let connectors): selectConnectors(connectors.copy)
        case .part(let part): selectPart(part.id)
        case .layers(let layers): addRange(layers.mesh, nil)
        case .range(let range): selectRange(range.id)
        case .instances(let instances): select(PlateInstanceId(mesh: instances.mesh, instance: 0), false)
        case .copy(let copy): select(copy.id, false)
        }
    }
}

/// The search bar above the object list (Sidebar's m_search_bar) and what it
/// finds (Search::SearchObjectDialog): the search opens when the bar takes the
/// focus, and then the rows it finds stand in for the list's.
///
/// iOS: the sidebar keeps it in its state (`@State private var objectSearch =
/// ObjectListSearchState()`), as rememberObjectListSearch() remembers it.
/// SwiftUI has no FocusManager: the bar lets the focus go itself once the
/// search closes. iOS has no Back, which BackHandler closes the search with on Android.
@MainActor
@Observable
final class ObjectListSearchState {
    var text = ""
    private(set) var active = false

    /// The row a pick shows once the list's rows are back (ensure_current_item_visible()); null for none.
    var reveal: ObjectListTarget?

    init() {}

    /// SearchObjectDialog::Popup(): the bar took the focus, and the search starts empty.
    func open() {
        if active { return }
        active = true
        text = ""
    }

    /// SearchObjectDialog::Die() and wxCUSTOMEVT_EXIT_SEARCH: the search closes, the bar empties and lets the focus go.
    func close() {
        dismiss()
        // focusManager.clearFocus(): the bar's own, once it sees the search closed (ObjectSearchBar).
    }

    /// SearchObjectDialog::Dismiss(): the focus went elsewhere.
    func dismiss() {
        active = false
        text = ""
    }

    /// SearchItem::on_mouse_left_up(): the search closes and the row is picked, which the list then shows.
    func choose(_ found: ObjectListFound, _ onChoose: (ObjectListTarget) -> Void) {
        reveal = found.target
        close()
        onChoose(found.target)
    }
}

/// The rows the search goes through while it is open, each named after the rows it hangs under.
@MainActor
func objectSearchRows(_ state: SidebarUiState, _ search: ObjectListSearchState, catalog: OrcaCatalog) -> [ObjectListName] {
    search.active ? ObjectListSearch.names(objectListTree(state, catalog: catalog)) : []
}

/// The search bar, and while the search is open the `rows` its text finds in
/// place of the object list. The text is read here, so that typing only
/// rebuilds the list.
///
/// LazyListScope.objectSearchItems(): the rows, each with Kotlin's key as its
/// id, for the sidebar's List or LazyVStack.
@MainActor
func objectSearchItems(
    _ search: ObjectListSearchState,
    _ rows: [ObjectListName],
    onChoose: @escaping (ObjectListTarget) -> Void
) -> some View {
    ObjectSearchItems(search: search, rows: rows, onChoose: onChoose)
}

private struct ObjectSearchItems: View {
    let search: ObjectListSearchState
    let rows: [ObjectListName]
    let onChoose: (ObjectListTarget) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        ObjectSearchBar(search: search)
            .id(searchKey)
        if search.active {
            let found = ObjectListSearch.search(rows, search.text)
            if found.isEmpty {
                Text(CoreUIStrings.settingsSearchEmpty)
                    .foregroundStyle(theme.colors.textSide)
                    .font(theme.typography.body13)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id("\(searchKey):empty")
            }
            ForEach(found.indices.map(FoundItem.init)) { item in
                FoundRow(found: found[item.at]) { search.choose(found[item.at], onChoose) }
            }
        }
    }
}

/// An item of the found rows under its key (Compose's items(count, key)).
private struct FoundItem: Identifiable {
    let at: Int
    var id: String { foundKey(at) }
}

private let searchKey = "object-search"

private func foundKey(_ at: Int) -> String { "\(searchKey):\(at)" }

/// Plater's search bar: the search icon, and the hint until something is typed.
/// It takes the accent for its border while the search is open, as the
/// desktop bar does; the cross closes the search.
///
/// iOS: the keyboard's Search key lets the focus go with the keyboard, which
/// keeps the search open, as the Android bar keeps the focus once its keyboard
/// hides; the focus going to another field dismisses it.
private struct ObjectSearchBar: View {
    let search: ObjectListSearchState
    @FocusState private var focused: Bool
    /// The Search key hid the keyboard, whose focus goes with it.
    @State private var keyboardHidden = false
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        HStack(spacing: 0) {
            OrcaIconView(.search, tint: colors.textSide, size: theme.dimensions.iconSmall)
            ZStack(alignment: .leading) {
                if search.text.isEmpty {
                    Text(catalog.translate("Search plate, object and part."))
                        .foregroundStyle(colors.textSide)
                        .font(theme.typography.body14)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .accessibilityHidden(true)
                }
                TextField(
                    text: Binding(get: { search.text }, set: { search.text = $0 }),
                    prompt: Text(verbatim: "")
                ) {
                    Text(catalog.translate("Search plate, object and part."))
                }
                .font(theme.typography.body14)
                .foregroundStyle(colors.text)
                .tint(colors.accent)
                .lineLimit(1)
                .submitLabel(.search)
                .focused($focused)
                .onSubmit { keyboardHidden = true }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 8)
            if search.active {
                OrcaIconButton(.cross, contentDescription: CoreUIStrings.clearSearch, onClick: { search.close() })
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(height: 40)
        .frame(maxWidth: .infinity)
        .background(colors.buttonBackground, in: shape)
        .overlay(shape.strokeBorder(search.active ? colors.accent : Color.clear, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        // onFocusChanged { if (it.isFocused) search.open() else search.dismiss() }
        .onChange(of: focused) { _, isFocused in
            if isFocused {
                search.open()
            } else if keyboardHidden {
                keyboardHidden = false
            } else {
                search.dismiss()
            }
        }
        // focusManager.clearFocus() of close(): the search closed, the bar lets the focus go.
        .onChange(of: search.active) { _, active in
            if !active { focused = false }
        }
    }
}

/// SearchItem: the row's name, with the text it was found by in bold; a touch tints it as the desktop item's hover does.
private struct FoundRow: View {
    let found: ObjectListFound
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        // Body14 in bold is Head14.
        var bold = AttributeContainer()
        bold.font = theme.typography.head14
        return Button(action: onClick) {
            Text(Compose.annotatedString(found.name, found.matches.map { Compose.TextSpan($0.lowerBound..<$0.upperBound + 1, bold) }))
                .foregroundStyle(theme.colors.text)
                .font(theme.typography.body14)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        }
        .buttonStyle(FoundRowStyle())
    }
}

/// collectIsPressedAsState(): the row in the selection's colour while a finger is on it, without the system's highlight.
private struct FoundRowStyle: ButtonStyle {
    @Environment(\.orcaTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? theme.colors.accentSelected : Color.clear)
            .contentShape(Rectangle())
    }
}

/// What Kotlin's strings and Compose's buildAnnotatedString { append(text);
/// addStyle(style, start, end) } give the search, as core/ui's compose/
/// (KotlinStrings.swift, AnnotatedText.swift) has them for its own views alone.
private enum Compose {
    /// Kotlin's indexOf(other, startIndex, ignoreCase = true): the first UTF-16
    /// index from `startIndex` where `other` stands in `string`, unit for unit, two
    /// units alike when their upper or their lower cases are, as Char.equals(ignoreCase)
    /// compares them; -1 where it does not.
    static func indexOfIgnoringCase(_ string: String, _ other: String, _ startIndex: Int) -> Int {
        let units = Array(string.utf16)
        let target = Array(other.utf16)
        var start = max(startIndex, 0)
        while start + target.count <= units.count {
            var matches = true
            for offset in 0..<target.count where !unitsEqualIgnoringCase(units[start + offset], target[offset]) {
                matches = false
                break
            }
            if matches { return start }
            start += 1
        }
        return -1
    }

    /// Char.equals(other, ignoreCase = true) of two UTF-16 units: alike when their
    /// upper cases are, or the lower cases of those; a surrogate equals only itself.
    static func unitsEqualIgnoringCase(_ first: UInt16, _ second: UInt16) -> Bool {
        if first == second { return true }
        guard let a = Unicode.Scalar(first), let b = Unicode.Scalar(second) else { return false }
        let upperA = simpleUppercase(a)
        let upperB = simpleUppercase(b)
        return upperA == upperB || simpleLowercase(upperA) == simpleLowercase(upperB)
    }

    /// Character.toUpperCase() and toLowerCase(), which map a character to one
    /// character: the full mapping where it gives one scalar, the scalar itself
    /// where it gives more.
    static func simpleUppercase(_ scalar: Unicode.Scalar) -> Unicode.Scalar {
        let mapping = scalar.properties.uppercaseMapping.unicodeScalars
        return mapping.count == 1 ? mapping.first! : scalar
    }

    static func simpleLowercase(_ scalar: Unicode.Scalar) -> Unicode.Scalar {
        let mapping = scalar.properties.lowercaseMapping.unicodeScalars
        return mapping.count == 1 ? mapping.first! : scalar
    }

    /// A style over the UTF-16 units `range` of a text: Compose's addStyle(style, start, end).
    struct TextSpan {
        let range: Swift.Range<Int>
        let style: AttributeContainer

        init(_ range: Swift.Range<Int>, _ style: AttributeContainer) {
            self.range = range
            self.style = style
        }
    }

    /// `text` with the styles of `spans`, a later span over an earlier one, as
    /// Compose merges them. A code point takes the styles of the spans that hold
    /// one of its UTF-16 units.
    static func annotatedString(_ text: String, _ spans: [TextSpan]) -> AttributedString {
        if spans.isEmpty { return AttributedString(text) }
        var result = AttributedString()
        var run = ""
        var runSpans: [Int] = []
        func flush() {
            if run.isEmpty { return }
            var piece = AttributedString(run)
            for index in runSpans { piece.mergeAttributes(spans[index].style) }
            result += piece
            run = ""
        }
        var offset = 0
        for scalar in text.unicodeScalars {
            let units = offset..<offset + scalar.utf16.count
            let applying = spans.indices.filter { spans[$0].range.overlaps(units) }
            if applying != runSpans {
                flush()
                runSpans = applying
            }
            run.unicodeScalars.append(scalar)
            offset = units.upperBound
        }
        flush()
        return result
    }
}
