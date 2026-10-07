// Port of :domain plate/ObjectListSelection.kt of the Android version.

import CoreModel

/// A Ctrl-click on a row of the object list, which the list gives while it
/// picks several items: ObjectList::check_last_selection() and
/// fix_multiselection_conflicts(). The list holds objects and their copies
/// (smInstance), volumes of one object (smVolume) or height ranges of one
/// object (smLayer), never a mix: a volume, a range or a copy that does not
/// fit what it holds is refused with "Selection conflicts" and the selection
/// stays; an object's row picked among volumes or ranges leaves them as they
/// are. With nothing selected the row is picked alone.
public final class PickListItemUseCase: Sendable {
    private let repository: PlateRepository

    public init(repository: PlateRepository) {
        self.repository = repository
    }

    /// The row of a copy ([copyRow], an itInstance row), or of its object, which picks its first copy as a tap on it does.
    public func copy(_ id: PlateInstanceId, copyRow: Bool) {
        repository.update { state in
            if state.objects.withMesh(id.mesh)?.instances.getOrNull(id.instance) == nil { return }
            let mode = state.listSelectionMode()
            switch mode {
            case .volume, .layer:
                if copyRow { state = state.conflicting(mode) }
            case .undef:
                state = state.withCopies([id])
            case .instance:
                state = state.withCopies(state.selectedInstances.contains(id) ? state.selectedInstances.subtracting([id]) : state.selectedInstances.union([id]))
            }
        }
    }

    /// The row of a volume (ModelObject::volumes, its own mesh at 0).
    public func part(_ id: ObjectPartId) {
        repository.update { state in
            if state.objects.withMesh(id.mesh)?.volumeAt(id.index) == nil { return }
            let current = state.selectedPart
            let mode = state.listSelectionMode()
            switch mode {
            case .undef:
                state.selectedInstances = [PlateInstanceId(mesh: id.mesh, instance: 0)]
                state.selectedPart = id
                state.selectedPartGroup = []
                state.selectedRange = nil
                state.selectedConnectors = nil
            case .instance, .layer:
                state = state.conflicting(mode)
            case .volume:
                guard let current, current.mesh == id.mesh else {
                    state = state.conflicting(mode)
                    return
                }
                // List minus its first occurrence of the part, or plus the part.
                var group = state.selectedParts()
                if let index = group.firstIndex(of: id) { group.remove(at: index) } else { group.append(id) }
                if group.isEmpty {
                    state.selectedPart = nil
                    state.selectedPartGroup = []
                } else if group.count == 1 {
                    state.selectedPart = group[0]
                    state.selectedPartGroup = []
                } else {
                    state.selectedPart = group.contains(current) ? current : group[0]
                    state.selectedPartGroup = Set(group)
                }
            }
        }
    }

    /// The row of a height range: several ranges of one object are edited and copied together.
    public func range(_ id: LayerRangeId) {
        repository.update { state in
            if (state.objects.withMesh(id.mesh)?.layerRanges.count ?? 0) <= id.index { return }
            let current = state.selectedRange
            let mode = state.listSelectionMode()
            switch mode {
            case .undef:
                state.selectedInstances = [PlateInstanceId(mesh: id.mesh)]
                state.selectedPart = nil
                state.selectedRange = id
                state.selectedRangeGroup = []
                state.selectedConnectors = nil
                state.layerRangeEditor = .layerHeight
            case .instance, .volume:
                state = state.conflicting(mode)
            case .layer:
                guard let current, current.mesh == id.mesh else {
                    state = state.conflicting(mode)
                    return
                }
                // List minus its first occurrence of the range, or plus the range.
                var group = state.selectedRanges()
                if let index = group.firstIndex(of: id) { group.remove(at: index) } else { group.append(id) }
                if group.isEmpty {
                    state.selectedRange = nil
                    state.selectedRangeGroup = []
                } else if group.count == 1 {
                    state.selectedRange = group[0]
                    state.selectedRangeGroup = []
                } else {
                    state.selectedRange = group.contains(current) ? current : group[0]
                    state.selectedRangeGroup = Set(group)
                }
            }
        }
    }
}

// PickListItemUseCase's private member extensions.
private extension PlateState {
    func withCopies(_ selected: LinkedHashSet<PlateInstanceId>) -> PlateState {
        var state = self
        state.selectedInstances = selected
        state.selectedPart = nil
        state.selectedPartGroup = []
        state.selectedRange = nil
        state.selectedConnectors = nil
        return state
    }

    /// check_last_selection()'s show_info(): the selection stays, and "Selection conflicts" says why, by what it holds.
    func conflicting(_ mode: ListSelectionMode) -> PlateState {
        var state = self
        state.plateNotices = plateNotices + [selectionConflicts(mode == .instance)]
        return state
    }
}

/// ObjectList's SELECTION_MODE of what the list holds selected (update_selection_mode()).
private enum ListSelectionMode: Hashable, Sendable, CaseIterable { case undef, instance, volume, layer }

private extension PlateState {
    /// The connectors' info item, as any item the list selects with an object, counts as smInstance.
    func listSelectionMode() -> ListSelectionMode {
        if selectedRange != nil { return .layer }
        if selectedPart != nil { return .volume }
        if !selectedInstances.isEmpty { return .instance }
        return .undef
    }
}

/// The message box of check_last_selection(), "Info", with the rule of what the list holds: [objects], or volumes or ranges.
private func selectionConflicts(_ objects: Bool) -> SettingsDialog {
    SettingsDialog(
        id: "selection_conflicts",
        icon: .info,
        title: [OrcaText(msgid: "Info")],
        text: [
            OrcaText(msgid: "Selection conflicts"),
            OrcaText(msgid: "%s", args: ["\n\n"]),
            OrcaText(
                msgid: objects
                    ? "If the first selected item is an object, the second should also be an object."
                    : "If the first selected item is a part, the second should be a part in the same object."
            ),
        ],
        question: false,
        yes: nil,
        no: nil
    )
}
