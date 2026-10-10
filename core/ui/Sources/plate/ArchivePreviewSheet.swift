// Port of :core:ui plate/ArchivePreviewSheet.kt of the Android version.

import CoreDesignSystem
import CoreModel
import SwiftUI

/// FileArchiveDialog ("Archive preview"): the archive's model and project
/// files under the folders they sit in, each with its check box, and a
/// folder's check box for every file under it; "All" and "None" pick every
/// file or none, "Open" loads those picked. A phone shows the tree as a list
/// in a sheet, a larger window as a dialog 45 em wide (FileArchiveDialog's
/// SetSize()), and dismissing it is Cancel.
///
/// Shown while `preview` is set: on a phone a bottom sheet at half the screen
/// or all of it, on a larger window a dialog in its middle, as tall as the
/// tree within the window; a swipe down, or a tap beside the dialog, is Cancel.
public struct ArchivePreviewSheet: ViewModifier {
    let preview: ArchivePreview?
    let onAnswer: ([ArchiveEntry]?) -> Void

    public init(preview: ArchivePreview?, onAnswer: @escaping ([ArchiveEntry]?) -> Void) {
        self.preview = preview
        self.onAnswer = onAnswer
    }

    public func body(content: Content) -> some View {
        content.orcaSheet(value: preview, onDismissRequest: { onAnswer(nil) }, dialogWidth: archiveDialogWidth) { preview in
            ArchivePreviewContent(preview: preview, onAnswer: onAnswer)
        }
    }
}

extension View {
    /// ArchivePreviewSheet while `preview` is set.
    public func archivePreviewSheet(preview: ArchivePreview?, onAnswer: @escaping ([ArchiveEntry]?) -> Void) -> some View {
        modifier(ArchivePreviewSheet(preview: preview, onAnswer: onAnswer))
    }
}

/// An item of the list: a folder, with its path, or a file, at its depth.
private enum ArchiveItem: Identifiable {
    case folder(String)
    case file(ArchiveEntry, depth: Int)

    var id: String {
        switch self {
        case .folder(let folder): "folder:\(folder)"
        case .file(let entry, _): "file:\(entry.path):\(entry.size)"
        }
    }
}

private struct ArchivePreviewContent: View {
    let preview: ArchivePreview
    let onAnswer: ([ArchiveEntry]?) -> Void
    // remember(preview): the files picked, which another preview starts again.
    @State private var picked: Set<ArchiveEntry>
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(preview: ArchivePreview, onAnswer: @escaping ([ArchiveEntry]?) -> Void) {
        self.preview = preview
        self.onAnswer = onAnswer
        _picked = State(initialValue: Set(preview.picked))
    }

    var body: some View {
        let colors = theme.colors
        let folders = LinkedHashMap(grouping: preview.entries, by: { $0.path.substringBeforeLast("/", missingDelimiterValue: "") })
        let items: [ArchiveItem] = folders.flatMap { folder, files -> [ArchiveItem] in
            (folder.isEmpty ? [] : [.folder(folder)]) + files.map { .file($0, depth: folder.isEmpty ? 0 : 1) }
        }
        VStack(alignment: .leading, spacing: 0) {
            Text(catalog.translate("Archive preview"))
                .foregroundStyle(colors.text)
                .font(theme.typography.head16)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            Text(preview.name)
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body13)
                .lineLimit(1)
                .padding(.leading, 16)
                .padding(.trailing, 16)
                .padding(.bottom, 8)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(items) { item in
                        switch item {
                        case .folder(let folder):
                            // A folder's toggle sets every file under it.
                            let prefix = Array((folder + "/").utf16)
                            let under = preview.entries.filter { $0.path.utf16.starts(with: prefix) }
                            let state: Bool? = if under.allSatisfy({ picked.contains($0) }) {
                                true
                            } else if !under.contains(where: { picked.contains($0) }) {
                                false
                            } else {
                                nil
                            }
                            ArchiveRow(name: folder, checked: state, depth: 0, folder: true) { on in
                                picked = on ? picked.union(under) : picked.subtracting(under)
                            }
                        case .file(let entry, let depth):
                            ArchiveRow(name: entry.path.substringAfterLast("/"), checked: picked.contains(entry), depth: depth, folder: false) { on in
                                if on { picked.insert(entry) } else { picked.remove(entry) }
                            }
                        }
                    }
                }
            }
            HStack(alignment: .center, spacing: 8) {
                OrcaButton(catalog.translate("All"), onClick: { picked = Set(preview.entries) }, style: .regular)
                OrcaButton(catalog.translate("None"), onClick: { picked = [] }, style: .regular)
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    // FileArchiveDialog::on_open_button(): the files in the archive's order.
                    OrcaButton(catalog.translate("Open"), onClick: { onAnswer(preview.entries.filter { picked.contains($0) }) })
                }
                .frame(maxWidth: .infinity)
            }
            .padding(16)
        }
        .onChange(of: preview) { picked = Set(preview.picked) }
    }
}

private struct ArchiveRow: View {
    let name: String
    let checked: Bool?
    let depth: Int
    let folder: Bool
    let onCheckedChange: (Bool) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            OrcaCheckBox(checked: checked, onCheckedChange: onCheckedChange)
            Text(name)
                .foregroundStyle(folder ? theme.colors.textSide : theme.colors.text)
                .font(theme.typography.body14)
                .lineLimit(1)
        }
        .padding(.leading, 8 + 24 * CGFloat(depth))
        .padding(.trailing, 16)
        .frame(maxWidth: .infinity, minHeight: theme.dimensions.minimumTouchTarget, alignment: .leading)
    }
}

/// FileArchiveDialog's SetSize(): 45 em.
private let archiveDialogWidth: CGFloat = 460
