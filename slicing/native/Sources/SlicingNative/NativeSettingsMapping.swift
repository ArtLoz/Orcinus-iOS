import CoreModel
import NativeBridge

// The Android version's NativeSettingsMapping.kt: the settings tabs' values as
// the bridge passes them, and back. Kotlin hands the bridge flat arrays and
// numbers, which native_bridge.cpp turns into the facade's structures; the
// generated bridge takes and gives the structures themselves.

extension PresetKind {
    /// PresetKind in orca_engine_adapter.hpp.
    var native: NativePresetKind {
        NativePresetKind(rawValue: Int64(ordinal)) ?? .print
    }
}

extension SettingsMode {
    /// SettingsMode in orca_engine_adapter.hpp.
    var native: NativeSettingsMode {
        NativeSettingsMode(rawValue: Int64(ordinal)) ?? .simple
    }
}

extension LinkedHashMap<String, Bool> {
    /// answerIds() and answerFlags() of the Kotlin file: the answers to a
    /// change's questions, dialog ids with their Yes, in their order. Kotlin
    /// passes them as two parallel arrays, which native_bridge.cpp's
    /// to_answers() pairs up into the facade's DialogAnswers.
    func nativeAnswers() -> [(String, Bool)] {
        map { ($0.key, $0.value) }
    }
}

extension NativeSettingDefinitions {
    func toTabOutcome(_ kind: PresetKind) -> SettingsTabOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not describe the settings")))
        }
        return .success(.init(tab: SettingsTab(kind: kind, definitions: LinkedHashMap(settings.map { ($0.key, $0.toDefinition()) }))))
    }
}

private extension NativeSettingDefinition {
    func toDefinition() -> SettingDefinition {
        let settingType: SettingType = switch type {
        case 0: .none
        case 1: .float
        case 2: .int
        case 3: .string
        case 4: .percent
        case 5: .floatOrPercent
        case 6: .point
        case 7: .point3
        case 8: .bool
        case 9: .enum
        case vectorType + 1: .floats
        case vectorType + 2: .ints
        case vectorType + 3: .strings
        case vectorType + 4: .percents
        case vectorType + 5: .floatsOrPercents
        case vectorType + 6: .points
        case vectorType + 8: .bools
        case vectorType + 9: .enums
        default: .other
        }
        return SettingDefinition(
            key: key,
            type: settingType,
            label: label,
            sidetext: sidetext,
            category: category,
            mode: mode.toMode(),
            control: SettingControl.allCases.getOrNull(Int(guiType)) ?? .default,
            enumValues: enumValues,
            enumLabels: enumLabels,
            multiline: multiline,
            fullWidth: fullWidth,
            isCode: isCode,
            height: Int(height)
        )
    }
}

extension NativePresetSettings {
    func toOutcome() -> PresetSettingsOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not apply the settings")))
        }
        if hasQuestion {
            return .question(.init(question: question.toDialog(), loadsSelection: questionLoadsSelection))
        }
        return .success(.init(
            settings: PresetSettings(
                kind: PresetKind.allCases[Int(kind.rawValue)],
                preset: preset,
                label: label,
                dirty: dirty,
                savedDirty: savedDirty,
                isDefault: isDefault,
                isSystem: isSystem,
                hasParent: hasParent,
                canDelete: canDelete,
                mode: mode.rawValue.toMode(),
                pages: pages.map { $0.toPage() },
                activePage: activePage,
                variants: variants,
                variant: Int(variant),
                extruderSync: extruderSync,
                settings: settings.map { $0.toState() },
                saveName: saveName,
                saveNameCopySuffix: saveNameCopySuffix,
                // Every object's keys and values, paired up.
                modelSettings: hasModelSettings ? modelSettings.map(SlicingNative.modelSettings) : nil
            ),
            notices: notices.map { $0.toDialog() }
        ))
    }
}

private extension NativeSettingsPage {
    func toPage() -> SettingsPage {
        SettingsPage(
            title: title,
            label: label.map { $0.toText() },
            icon: icon,
            groups: groups.map { group in SettingsGroup(title: group.title, icon: group.icon, lines: group.lines.map { $0.toLine() }) },
            modified: modified
        )
    }
}

private extension NativeSettingsLine {
    func toLine() -> SettingsLine {
        SettingsLine(
            label: label,
            tooltip: tooltip,
            separator: separator,
            widget: SettingWidget.allCases.getOrNull(Int(widget.rawValue)) ?? SettingWidget.none,
            hasOverride: hasOverride,
            options: options.map { option in
                SettingsLineOption(
                    id: option.id,
                    key: option.key,
                    index: Int(option.index),
                    label: option.label,
                    fullWidth: option.fullWidth,
                    isCode: option.isCode,
                    multiline: option.multiline,
                    height: Int(option.height),
                    editCustomGcode: option.editCustomGcode
                )
            },
            labelPath: labelPath
        )
    }
}

private extension NativeSettingState {
    func toState() -> SettingState {
        SettingState(
            id: id,
            key: key,
            value: value,
            modified: modified,
            system: system,
            enabled: enabled,
            visible: visible,
            choices: hasChoices ? zip(choiceValues, choiceLabels).map(SettingChoice.init) : nil,
            nullable: nullable,
            isNil: isNil,
            mixed: mixed,
            overrideEnabled: overrideEnabled,
            listValues: listValues,
            savedListValues: savedListValues,
            // Why the field is disabled or its line hidden; an empty text when the tab gave no reason.
            disabledReason: disabledReason.msgid.isEmpty ? nil : disabledReason.toText()
        )
    }
}

extension NativePresetCreation {
    /// PresetCreation in orca_engine_adapter.hpp.
    func toOutcome() -> PresetCreationOutcome {
        if status != .success {
            .failure(.init(message: message.ifBlank("OrcaSlicer could not create the filament")))
        } else if hasQuestion {
            .question(.init(question: question.toDialog()))
        } else {
            .success(.init(name: name))
        }
    }
}

extension NativeSettingsDialog {
    func toDialog() -> SettingsDialog {
        SettingsDialog(
            id: id,
            icon: DialogIcon.allCases.getOrNull(Int(icon.rawValue)) ?? .warning,
            title: title.map { $0.toText() },
            text: text.map { $0.toText() },
            question: question,
            yes: yes.msgid.isEmpty ? nil : yes.toText(),
            no: no.msgid.isEmpty ? nil : no.toText(),
            checkbox: checkbox.msgid.isEmpty ? nil : checkbox.toText(),
            checked: checked
        )
    }
}

extension NativeUiText {
    func toText() -> OrcaText {
        OrcaText(
            msgid: msgid,
            args: args,
            translateArgs: translateArgs,
            context: context,
            msgidPlural: msgidPlural,
            count: count
        )
    }
}

extension NativePresetNameValidation {
    func toOutcome() -> PresetNameOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not check the name")))
        }
        return .success(.init(validation: PresetNameValidation(
            check: PresetNameCheck.allCases.getOrNull(Int(check.rawValue)) ?? .invalid,
            info: info.map { $0.toText() },
            existing: existing,
            existingInProject: existingInProject,
            editedInProject: editedInProject
        )))
    }
}

extension NativeAppConfigValues {
    /// The values of [keys], in their order.
    func toOutcome(_ keys: [String]) -> AppConfigOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not read its app configuration")))
        }
        return .success(.init(values: LinkedHashMap(zip(keys, values))))
    }
}

extension NativePresetNames {
    func toOutcome() -> PresetNamesOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not list the presets")))
        }
        return .success(.init(names: names))
    }
}

private extension Int64 {
    func toMode() -> SettingsMode {
        SettingsMode.allCases.getOrNull(Int(self)) ?? .develop
    }
}

/// coVectorType in libslic3r/Config.hpp.
private let vectorType: Int64 = 0x4000

extension NativeBedShapeState {
    /// BedShapeState in orca_engine_adapter.hpp.
    func toOutcome() -> BedShapeOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not describe the shape of the plate")))
        }
        return .success(.init(shape: BedShape(
            kind: BedShapeKind.allCases.getOrNull(Int(kind.rawValue)) ?? .rectangle,
            sizeX: sizeX,
            sizeY: sizeY,
            originX: originX,
            originY: originY,
            diameter: diameter,
            texture: texture,
            model: model,
            points: SlicingNative.points(points)
        )))
    }
}

extension NativeGcodePlaceholders {
    /// GcodePlaceholders in orca_engine_adapter.hpp.
    func toOutcome() -> GcodePlaceholdersOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not list the G-code placeholders")))
        }
        return .success(.init(placeholders: GcodePlaceholders(
            value: value,
            placeholders: placeholders.map { node in
                GcodePlaceholder(
                    parent: Int(node.parent),
                    type: GcodePlaceholderType.allCases.getOrNull(Int(node.type.rawValue)) ?? .group,
                    label: node.label.map { $0.toText() },
                    key: node.key,
                    text: node.text,
                    icon: node.icon,
                    expanded: node.expanded
                )
            }
        )))
    }
}

extension NativeGcodePlaceholderInfo {
    /// GcodePlaceholderInfo in orca_engine_adapter.hpp.
    func toInfo() -> GcodePlaceholderInfo {
        GcodePlaceholderInfo(
            label: label.map { $0.toText() },
            type: type,
            description: description.map { $0.toText() },
            undefined: undefined
        )
    }
}

extension NativeSearchCatalog {
    /// SearchCatalog in orca_engine_adapter.hpp.
    func toOutcome() -> SearchCatalogOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not list its settings")))
        }
        return .success(.init(options: options.map { option in
            SearchOption(
                kind: PresetKind.allCases.getOrNull(Int(option.kind.rawValue)) ?? .print,
                key: option.key,
                id: option.id,
                page: option.page.map { $0.toText() },
                group: option.group.map { $0.toText() },
                label: option.label.map { $0.toText() },
                mode: SettingsMode.allCases.getOrNull(Int(option.mode.rawValue)) ?? .simple,
                tooltip: option.tooltip.map { $0.toText() },
                labelPath: option.labelPath
            )
        }))
    }
}

extension NativeExtruderSync {
    /// ExtruderSync in orca_engine_adapter.hpp.
    func toOutcome() -> ExtruderSyncOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not describe what to copy")))
        }
        return .success(.init(sync: ExtruderSync(
            columns: columns,
            source: Int(source),
            title: title.map { $0.toText() },
            header: header.map { $0.toText() },
            rows: rows.map { row in
                ExtruderSyncRow(
                    key: row.key,
                    category: row.category.map { $0.toText() },
                    group: row.group.map { $0.toText() },
                    label: row.label.map { $0.toText() },
                    cells: row.cells.map { cell in
                        ExtruderSyncCell(index: Int(cell.index), copies: cell.copies, value: cell.value.map { $0.toText() })
                    }
                )
            }
        )))
    }
}

extension NativePresetChange {
    /// PresetChange in orca_engine_adapter.hpp.
    func toChange() -> PresetChange {
        PresetChange(
            id: id,
            category: category.map { $0.toText() },
            group: group.map { $0.toText() },
            label: label.map { $0.toText() },
            oldValue: oldValue.map { $0.toText() },
            newValue: newValue.map { $0.toText() }
        )
    }
}

extension NativeConfigTransfer {
    /// ConfigTransfer in orca_engine_adapter.hpp.
    func toOutcome() -> ConfigTransferOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not transfer the configuration")))
        }
        if !overwritePreset.isEmpty {
            return .overwrite(.init(preset: overwritePreset, names: names))
        }
        return .success(.init(names: names))
    }
}

extension NativePrinterConnection {
    /// PrinterConnection in orca_engine_adapter.hpp.
    func toOutcome() -> PrinterConnectionOutcome {
        if status != .success {
            return .failure(.init(message: message.ifBlank("OrcaSlicer could not read the printer's host")))
        }
        return .success(.init(connection: PrinterConnection(
            settings: modelSettings(settings),
            saveName: saveName,
            saveNameCopySuffix: saveNameCopySuffix,
            webUi: webui,
            apiKey: apiKey,
            bambuDeviceTab: bblDeviceTab,
            printerType: printerType,
            use3mf: use3mf
        )))
    }
}
