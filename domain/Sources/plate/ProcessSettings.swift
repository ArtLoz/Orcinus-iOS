import CoreConcurrency
import CoreModel
import SlicingAPI

/// "Copy Process Settings" (ObjectList::copy_settings_to_clipboard): the
/// settings of the item's object, with the item's own over them, wait for an
/// item of the same kind to take them.
public final class CopyProcessSettingsUseCase: Sendable {
    private let repository: any PlateRepository

    public init(repository: any PlateRepository) {
        self.repository = repository
    }

    public func callAsFunction(_ item: SettingsItem) {
        repository.update { state in
            guard let owner = state.objects.withMesh(item.mesh) else { return }
            guard let own = owner.settingsOf(item) else { return }
            let settings = if case .object = item { own } else { ModelSettings(owner.settings.values.merging(own.values)) }
            // The object list's clipboard holds settings now; the ranges it kept stay.
            state.settingsClipboard = SettingsClipboard(kind: item.kind, settings: settings)
            state.listClipboard?.holdsRanges = false
        }
    }
}

/// "Paste Process Settings" (ObjectList::paste_settings_into_list): the item's
/// settings become the copied ones, which the engine works out as the desktop
/// app does, as one step of Undo ("Paste settings"). The settings tabs show the
/// item's new settings, and G-code sliced before no longer applies.
public final class PasteProcessSettingsUseCase: Sendable {
    private let editor: any PresetSettingsEditor
    private let repository: any PlateRepository
    private let settingsTabs: PresetSettingsTabs
    private let applicationScope: AppScope

    public init(
        editor: any PresetSettingsEditor,
        repository: any PlateRepository,
        settingsTabs: PresetSettingsTabs,
        applicationScope: AppScope
    ) {
        self.editor = editor
        self.repository = repository
        self.settingsTabs = settingsTabs
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ item: SettingsItem) {
        let state = repository.state.value
        guard let clipboard = state.settingsClipboard, clipboard.kind == item.kind else { return }
        let owner = state.objects.withMesh(item.mesh)
        let target = owner?.settingsOf(item)
        guard !state.busy, let owner, let target else { return }
        applicationScope.launch {
            let parent: ModelSettings? = if case .object = item { nil } else { owner.settings }
            let outcome = await self.editor.pasteModelSettings(clipboard: clipboard.settings, target: target, parent: parent)
            guard case .success(let pasted) = outcome else { return }
            var changed = false
            self.repository.update { current in
                let latest = current.objects.withMesh(item.mesh)
                // The plate moved on meanwhile: the item's settings are no longer the ones pasted into.
                guard !current.busy, let latest, latest.settingsOf(item) == target else { return }
                changed = true
                var recorded = current.recorded()
                recorded.objects = current.objects.replaced(latest.withSettingsOf(item, pasted.settings))
                recorded.result = nil
                current = recorded
            }
            if changed { await self.settingsTabs.refresh() }
        }
    }

    /// paste_settings_into_list() over the objects the selection holds, or
    /// the volumes of one object it holds: each takes the copied settings, as
    /// one step of Undo.
    public func selected() {
        let state = repository.state.value
        let parts = Optional(state.selectedParts()).flatMap { $0.count > 1 ? $0 : nil }
        let items = parts?.map { SettingsItem.volume(SettingsItem.Volume(id: $0)) }
            ?? state.selectedObjectMeshes().map { SettingsItem.object(SettingsItem.Object(mesh: $0)) }
        guard let clipboard = state.settingsClipboard, clipboard.kind == (parts != nil ? .volume : .object) else { return }
        if state.busy || items.isEmpty { return }
        let targets = items.compactMap { item in state.objects.withMesh(item.mesh)?.settingsOf(item).map { (item, $0) } }
        applicationScope.launch {
            var pasted: [(SettingsItem, ModelSettings, ModelSettings)] = []
            for (item, target) in targets {
                // A volume's settings sit on its object's.
                let parent: ModelSettings? = if case .object = item { nil } else { state.objects.withMesh(item.mesh)?.settings }
                let outcome = await self.editor.pasteModelSettings(clipboard: clipboard.settings, target: target, parent: parent)
                if case .success(let outcome) = outcome { pasted.append((item, target, outcome.settings)) }
            }
            var changed = false
            self.repository.update { current in
                if current.busy { return }
                // An object that changed meanwhile keeps its change.
                let updated = pasted.compactMap { item, target, settings in
                    current.objects.withMesh(item.mesh).flatMap { $0.settingsOf(item) == target ? $0 : nil }?.withSettingsOf(item, settings)
                }
                if updated.isEmpty { return }
                changed = true
                var recorded = current.recorded()
                recorded.objects = updated.reduce(current.objects) { objects, plateObject in objects.replaced(plateObject) }
                recorded.result = nil
                current = recorded
            }
            if changed { await self.settingsTabs.refresh() }
        }
    }
}

/// The object menu's Flush Options (MenuFactory::append_menu_items_flush_options):
/// the check item switches the option for the object, starting from the value
/// the object has, or the process preset's when it has none. The desktop app
/// sets the object's config without a step of Undo; the settings shown follow.
public final class SetFlushOptionUseCase: Sendable {
    private let repository: any PlateRepository
    private let settingsTabs: PresetSettingsTabs
    private let applicationScope: AppScope

    public init(repository: any PlateRepository, settingsTabs: PresetSettingsTabs, applicationScope: AppScope) {
        self.repository = repository
        self.settingsTabs = settingsTabs
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ mesh: ScenePath, _ option: FlushOption) {
        var changed = false
        repository.update { state in
            let target = state.objects.withMesh(mesh)
            guard !state.busy, let target, state.flushing.primeTower else { return }
            let current = target.flushesInto(option, process: state.flushing.flushInto)
            changed = true
            state.objects = state.objects.replaced(
                target.withSettings(ModelSettings(target.settings.values.merging([option.key: configBool(!current)])))
            )
            state.result = nil
        }
        if changed { applicationScope.launch { await self.settingsTabs.refresh() } }
    }
}

/// "Enable painted fuzzy skin for this object" of GLGizmoFuzzySkin's warning:
/// the object's fuzzy skin becomes "Painted only" (FuzzySkinType::None), so
/// what is painted takes effect. The desktop app sets the object's config
/// without a step of Undo; the settings shown follow.
public final class EnablePaintedFuzzySkinUseCase: Sendable {
    private let repository: any PlateRepository
    private let settingsTabs: PresetSettingsTabs
    private let applicationScope: AppScope

    public init(repository: any PlateRepository, settingsTabs: PresetSettingsTabs, applicationScope: AppScope) {
        self.repository = repository
        self.settingsTabs = settingsTabs
        self.applicationScope = applicationScope
    }

    public func callAsFunction(_ mesh: ScenePath) {
        var changed = false
        repository.update { state in
            let target = state.objects.withMesh(mesh)
            guard !state.busy, let target else { return }
            changed = true
            state.objects = state.objects.replaced(
                target.withSettings(ModelSettings(target.settings.values.merging([fuzzySkin: fuzzySkinPaintedOnly])))
            )
            state.result = nil
        }
        if changed { applicationScope.launch { await self.settingsTabs.refresh() } }
    }
}

/// The fuzzy_skin option, and its "Painted only" as OrcaSlicer writes it into a project.
private let fuzzySkin = "fuzzy_skin"
private let fuzzySkinPaintedOnly = "none"

/// ConfigOptionBool as OrcaSlicer writes it into a project.
private func configBool(_ value: Bool) -> String { value ? "1" : "0" }

extension PlateObject {
    /// ObjectList::get_item_config(): the settings of the item itself.
    func settingsOf(_ item: SettingsItem) -> ModelSettings? {
        switch item {
        case .object: settings
        case .volume(let volume): volumeAt(volume.id.index)?.settings
        case .layer(let layer): layerRanges.getOrNull(layer.id.index)?.settings
        }
    }

    func withSettingsOf(_ item: SettingsItem, _ settings: ModelSettings) -> PlateObject {
        switch item {
        case .object:
            return withSettings(settings)
        case .volume(let volume):
            return volumeAt(volume.id.index).map { part in
                var part = part
                part.settings = settings
                return withVolumeAt(volume.id.index, part)
            } ?? self
        case .layer(let layer):
            return layerRanges.getOrNull(layer.id.index).map { range in
                var range = range
                range.settings = settings
                return withLayerRangeAt(layer.id.index, range)
            } ?? self
        }
    }
}
