// Port of :feature:project ProjectScreen.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import ImageIO
import QuickLook
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The Project tab with its view model; [shown] tells when the tab is the one shown.
///
/// iOS: a document opens in Quick Look, iOS's viewer of the files an app
/// holds, from which its share button hands it to another app, where the
/// Android version's chooser picks the app that views it (ACTION_VIEW). The
/// editor's BackHandler has no counterpart: a tab has no Back on iOS, and the
/// editor's "Return" stands for it.
public struct ProjectRoute: View {
    private let viewModel: ProjectViewModel
    /// The document Quick Look shows.
    @State private var opened: URL?

    public init(viewModel: ProjectViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let viewModel = self.viewModel
        let state = viewModel.state
        Group {
            if state.editing {
                ProjectEditor(state: state, viewModel: viewModel)
            } else {
                ProjectPage(info: state.info, onEdit: { viewModel.edit() }, onOpen: { viewModel.open($0) })
            }
        }
        // LaunchedEffect(Unit)
        .onAppear { viewModel.shown() }
        // LaunchedEffect(viewModel)
        .task(id: ObjectIdentifier(viewModel)) {
            for await document in viewModel.documents { opened = URL(string: document.value) }
        }
        .quickLookPreview($opened)
    }
}

/// The project page (resources/web/model/index.html): "No model information"
/// with "Edit Project Info", or the model's information, its accessories and
/// the profile's information, which the chips above scroll to and follow, as
/// the page's left menu does.
private struct ProjectPage: View {
    let info: ProjectInfo
    let onEdit: () -> Void
    let onOpen: (AuxiliaryFile) -> Void
    /// rememberScrollState(): the scroll the chips animate, and how far the page is scrolled.
    @State private var scroll = ScrollPosition(edge: .top)
    @State private var scrolled: CGFloat = 0
    /// Where each section starts in the page.
    @State private var sections: [Int: CGFloat] = [:]
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        if !info.hasContent {
            // EmptyArea
            VStack(spacing: 16) {
                NodpiPicture(name: "project_null")
                Text(catalog.translate("No model information"))
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                OrcaButton(catalog.translate("Edit Project Info"), onClick: onEdit)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.window)
        } else {
            // OnMenuSelected(): the section whose edge is nearest the top of the page.
            let selected = sections.keys.sorted().min { abs(sections[$0]! - scrolled) < abs(sections[$1]! - scrolled) } ?? 0
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    let menu = [catalog.translate("Model Information"), catalog.translate("Accessories"), catalog.translate("Profile Information")]
                    OrcaUnderlineTabs(menu, selectedIndex: selected, onSelect: { index in
                        if let top = sections[index] { withAnimation { scroll.scrollTo(y: top) } }
                    })
                    OrcaIconButton(.edit, contentDescription: catalog.translate("Edit Project Info"), onClick: onEdit)
                    Spacer()
                        .frame(width: 8)
                }
                .padding(.leading, OrcaSidebarToggleSpace)
                .frame(height: OrcaSidebarToggleSpace)
                // The safe area keeps the page off the home indicator and the screen's sides.
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        Section(onTop: { sections[0] = $0 }) { ModelBasic(info: info) }
                        Section(onTop: { sections[1] = $0 }) { ModelAccessories(info: info, onOpen: onOpen) }
                        Section(onTop: { sections[2] = $0 }) { ModelProfile(info: info) }
                    }
                    .coordinateSpace(.named(pageColumn))
                    // The page's text keeps a readable width on a large window.
                    .orcaContentWidth(OrcaPageWidth.text)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
                .scrollPosition($scroll)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    geometry.contentOffset.y + geometry.contentInsets.top
                } action: { _, offset in
                    scrolled = offset
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.window)
        }
    }
}

/// An InfoBlock of the page, which tells where it starts for the menu.
private struct Section<Content: View>: View {
    let onTop: (CGFloat) -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(pageColumn)).minY } action: { onTop($0) }
    }
}

/// Model_Basic: name, author (by the upload type), licence badge, pictures and description.
private struct ModelBasic: View {
    let info: ProjectInfo
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(catalog.translate("Model name") + ": " + info.modelName)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.head16)
                // ShowModelInfo(): the author's title follows the upload type.
                let authorType = switch info.origin.lowercased() {
                case "remix": catalog.translate("Remixed by")
                case "shared": catalog.translate("Shared by")
                default: catalog.translate("Created by")
                }
                Text(authorType + ": " + info.author)
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let badge = licenceBadge(info.license) {
                Image(badge, bundle: .module)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 36)
                    .accessibilityLabel(info.license)
            }
        }
        Pictures(files: info.filesIn(.modelPictures))
        Text(catalog.translate("Model description"))
            .foregroundStyle(colors.text)
            .font(theme.typography.head14)
        HtmlDescription(html: info.description)
    }
}

/// Model_Accessories: the bill of materials, the assembly guide and the others, each hidden while empty.
private struct ModelAccessories: View {
    let info: ProjectInfo
    @Environment(\.orcaCatalog) private var catalog
    let onOpen: (AuxiliaryFile) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let groups = [
            (catalog.translate("BOM"), info.filesIn(.billOfMaterials)),
            (catalog.translate("Assembly Guide"), info.filesIn(.assemblyGuide)),
            (catalog.translate("Other"), info.filesIn(.others)),
        ]
        Text(catalog.translate("Accessories") + " (" + String(groups.reduce(0) { $0 + $1.1.count }) + ")")
            .foregroundStyle(colors.text)
            .font(theme.typography.head14)
        let shown = groups.filter { !$0.1.isEmpty }
        ForEach(shown.indices, id: \.self) { index in
            let (title, files) = shown[index]
            Text(title + " (" + String(files.count) + ")")
                .foregroundStyle(colors.textSide)
                .font(theme.typography.body14)
                .padding(.top, 8)
            ForEach(files, id: \.self) { file in AccessoryRow(file: file, onOpen: onOpen) }
        }
    }
}

/// Model_Profile: the profile's name, author, pictures and description.
private struct ModelProfile: View {
    let info: ProjectInfo
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Text(catalog.translate("Profile name") + ": " + info.profileName)
            .foregroundStyle(colors.text)
            .font(theme.typography.head16)
        Text(catalog.translate("Profile Author") + ": " + info.profileAuthor)
            .foregroundStyle(colors.textSide)
            .font(theme.typography.body14)
        Pictures(files: info.filesIn(.profilePictures))
        Text(catalog.translate("Profile description"))
            .foregroundStyle(colors.text)
            .font(theme.typography.head14)
        HtmlDescription(html: info.profileDescription)
    }
}

/// ConstructFileHtml(): a picture's own image, or the icon of its type, its name, and the button that opens it.
private struct AccessoryRow: View {
    let file: AuxiliaryFile
    let onOpen: (AuxiliaryFile) -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let tail = file.name.substringAfterLast(".", "").lowercased()
        Button { onOpen(file) } label: {
            HStack(spacing: 12) {
                ZStack {
                    if imageTails.contains(tail) {
                        FileImage(file: file, scale: .fill)
                            .frame(width: 48, height: 48)
                    } else {
                        let icon = if excelTails.contains(tail) {
                            "project_excel"
                        } else if pdfTails.contains(tail) {
                            "project_pdf"
                        } else {
                            "project_default"
                        }
                        Image(icon, bundle: .module)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 40, height: 40)
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: 48, height: 48)
                Text(file.name)
                    .foregroundStyle(colors.text)
                    .font(theme.typography.body14)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .contentShape(theme.shapes.control)
        }
        .buttonStyle(.clickable(in: theme.shapes.control))
    }
}

/// Model_Preview_Image: the swiper of the pictures, which turns by itself every
/// three seconds while it has more than one, with the page's dots; a picture
/// touched opens full size, as the page's viewer does.
///
/// iOS: the pager is a horizontal scroll view that stops at each picture.
private struct Pictures: View {
    let files: [AuxiliaryFile]
    /// rememberPagerState(): the picture shown.
    @State private var page: Int? = 0
    @State private var viewed: AuxiliaryFile?
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        if !files.isEmpty {
            let current = page ?? 0
            VStack(spacing: 0) {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 8) {
                        ForEach(files.indices, id: \.self) { index in
                            Button { viewed = files[index] } label: {
                                FileImage(file: files[index], scale: .fit)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.clickable)
                            .containerRelativeFrame([.horizontal, .vertical])
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
                .scrollPosition(id: $page)
                .frame(maxWidth: .infinity)
                .aspectRatio(4 / 3, contentMode: .fit)
                if files.count > 1 {
                    HStack(spacing: 6) {
                        ForEach(files.indices, id: \.self) { index in
                            Circle()
                                .fill(index == current ? theme.colors.accent : theme.colors.border)
                                .frame(width: 8, height: 8)
                        }
                    }
                    .padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity)
            // LaunchedEffect(files)
            .task(id: files) {
                guard files.count > 1 else { return }
                while true {
                    do { try await Task.sleep(for: .milliseconds(3_000)) } catch { return }
                    withAnimation { page = ((page ?? 0) + 1) % files.count }
                }
            }
            // Dialog(usePlatformDefaultWidth = false): the picture across the window, which a touch closes.
            .fullScreenCover(isPresented: Binding(get: { viewed != nil }, set: { if !$0 { viewed = nil } })) {
                if let file = viewed {
                    FileImage(file: file, scale: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        // A tap anywhere closes the picture; a ripple over the whole screen would only flash.
                        .onTapGesture { viewed = nil }
                        .presentationBackground(dialogScrim)
                }
            }
        }
    }
}

/// AuxiliaryPanel: "Return", and the tabs "Basic Info" (DesignerPanel),
/// "Pictures", "Bill of Materials", "Assembly Guide" and "Others"
/// (AuFolderPanel), each folder's files with their own commands.
private struct ProjectEditor: View {
    let state: ProjectUiState
    let viewModel: ProjectViewModel
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let viewModel = self.viewModel
        let folders: [AuxiliaryFolder] = [.modelPictures, .billOfMaterials, .assemblyGuide, .others]
        let titles = [
            catalog.translate("Basic Info"),
            catalog.translate("Pictures"),
            catalog.translate("Bill of Materials"),
            catalog.translate("Assembly Guide"),
            catalog.translate("Others"),
        ]
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                OrcaButton(catalog.translate("Return"), onClick: { viewModel.done() }, icon: .assembleReturn)
            }
            .padding(.leading, OrcaSidebarToggleSpace)
            .frame(height: OrcaSidebarToggleSpace)
            .frame(maxWidth: .infinity, alignment: .leading)
            OrcaUnderlineTabs(titles, selectedIndex: state.editorTab, onSelect: { viewModel.selectTab($0) })
            // The safe area keeps the form off the home indicator and the screen's sides.
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if state.editorTab == 0 {
                        DesignerPage(info: state.info, viewModel: viewModel)
                    } else {
                        FolderPage(folder: folders[state.editorTab - 1], info: state.info, viewModel: viewModel)
                    }
                }
                // ProjectPanel's form keeps its fields to a form's width on a large window.
                .orcaContentWidth(OrcaPageWidth.text)
                .padding(16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.window)
        .renameDialog(file: state.renaming, error: state.renameError, onRename: { viewModel.rename($0) }, onCancel: { viewModel.cancelRename() })
    }
}

/// DesignerPanel: Author, Model Name, License and Description, each written as it changes.
///
/// iOS: the licences are iOS's menu, which a tap on the field opens.
private struct DesignerPage: View {
    let info: ProjectInfo
    let viewModel: ProjectViewModel
    // update_info(): the fields read the model's information when the panel opens.
    @State private var designer: String
    @State private var modelName: String
    @State private var description: String
    @FocusState private var descriptionFocused: Bool
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(info: ProjectInfo, viewModel: ProjectViewModel) {
        self.info = info
        self.viewModel = viewModel
        _designer = State(initialValue: info.designer)
        _modelName = State(initialValue: info.modelInfo ? info.modelName : "")
        _description = State(initialValue: info.modelInfo ? info.description : "")
    }

    var body: some View {
        let colors = theme.colors
        let viewModel = self.viewModel
        let license = info.modelInfo && ProjectInfo.licenses.contains(info.license) ? info.license : ""
        Text(catalog.translate("Author"))
            .foregroundStyle(colors.text)
            .font(theme.typography.body14)
        OrcaTextField(designer, onValueChange: {
            designer = $0
            viewModel.setDesigner($0)
        })
        Text(catalog.translate("Model Name"))
            .foregroundStyle(colors.text)
            .font(theme.typography.body14)
        OrcaTextField(modelName, onValueChange: {
            modelName = $0
            viewModel.setModelName($0)
        })
        Text(catalog.translate("License"))
            .foregroundStyle(colors.text)
            .font(theme.typography.body14)
        OrcaComboField(license, menu: {
            for choice in ProjectInfo.licenses {
                OrcaMenuItem(choice, onClick: { viewModel.setLicense(choice) })
            }
        })
        Text(catalog.translate("Description:"))
            .foregroundStyle(colors.text)
            .font(theme.typography.body14)
        // BasicTextField: the whole box is the field, at least 160 points tall.
        TextField(
            text: Binding(
                get: { description },
                set: {
                    description = $0
                    viewModel.setDescription($0)
                }
            ),
            axis: .vertical
        ) {
            Text(catalog.translate("Description:"))
        }
        .font(theme.typography.body14)
        .foregroundStyle(colors.text)
        .tint(colors.accent)
        .focused($descriptionFocused)
        .frame(maxWidth: .infinity, minHeight: 160 - 2 * 10, alignment: .topLeading)
        .padding(10)
        .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { descriptionFocused = true }
    }
}

/// AuFolderPanel: "Add File" and the folder's files. A file opens with the app
/// the system opens it with (AuFile::on_dclick()); its menu sets a picture as
/// the cover, renames it or deletes it, as the file's mask and corner do.
///
/// iOS: OpenMultipleDocuments is iOS's document picker of the folder's types,
/// whose documents become references by the `documentReference` environment
/// value the app's root sets.
private struct FolderPage: View {
    let folder: AuxiliaryFolder
    let info: ProjectInfo
    let viewModel: ProjectViewModel
    @State private var picking = false
    @Environment(\.documentReference) private var documentReference

    var body: some View {
        let viewModel = self.viewModel
        let folder = self.folder
        FlowRow(horizontalSpacing: 12, verticalSpacing: 12) {
            AddFileTile { picking = true }
            ForEach(info.filesIn(folder), id: \.self) { file in
                FileTile(
                    folder: folder,
                    file: file,
                    cover: folder == .modelPictures && info.modelInfo && info.coverFile == file.name,
                    onOpen: { viewModel.open(file) },
                    onCover: { viewModel.setCover(file) },
                    onRename: { viewModel.startRename(file) },
                    onDelete: { viewModel.delete(file) }
                )
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: contentTypes(mimeTypes[folder]!), allowsMultipleSelection: true) { result in
            viewModel.import(folder, ((try? result.get()) ?? []).map { documentReference($0) })
        }
    }
}

/// AuFile of the AddFileButton type.
private struct AddFileTile: View {
    let onClick: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        Button(action: onClick) {
            VStack(spacing: 8) {
                OrcaIconView(.auxiliaryAddFile, size: 32)
                Text(catalog.translate("Add File"))
                    .foregroundStyle(colors.textSide)
                    .font(theme.typography.body14)
            }
            .frame(width: tileWidth, height: tileHeight)
            .overlay(theme.shapes.control.strokeBorder(colors.border, lineWidth: 1))
            .contentShape(theme.shapes.control)
        }
        .buttonStyle(.clickable(in: theme.shapes.control))
    }
}

/// iOS: the tile opens its file with a tap anywhere but on its own buttons,
/// which take their taps first, as the Column's clickable leaves them theirs.
private struct FileTile: View {
    let folder: AuxiliaryFolder
    let file: AuxiliaryFile
    let cover: Bool
    let onOpen: () -> Void
    let onCover: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if folder == .modelPictures {
                    FileImage(file: file, scale: .fit)
                } else {
                    OrcaIconView(placeholderOf(folder, file), size: 96)
                }
                // AuFile::PaintForeground(): the cover's mark, "Cover" in white on it; the
                // desktop's corner holds the delete button here, which a phone always shows.
                if cover {
                    // auxiliary_cover.svg: a rounded rectangle of #009688.
                    Text(catalog.translate("Cover"))
                        .foregroundStyle(Color.white)
                        .font(theme.typography.body12)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(coverColor, in: RoundedRectangle(cornerRadius: 5, style: .circular))
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                // AuFile::PaintForeground(): the delete button in the corner.
                Button(action: onDelete) {
                    OrcaIcon.image(.auxiliaryDelete)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                        .padding(8)
                        .contentShape(Circle())
                }
                .buttonStyle(.clickable(in: Circle()))
                .accessibilityLabel(catalog.translate("Delete"))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            .frame(width: tileWidth, height: tileHeight - 40)
            // The file's edit mask, "Set as cover" and "Rename", which the desktop shows under the pointer.
            if folder == .modelPictures {
                MaskButton(label: catalog.translate("Set as cover"), onClick: onCover)
            }
            MaskButton(label: catalog.translate("Rename"), onClick: onRename)
            Text(file.name)
                .foregroundStyle(colors.text)
                .font(theme.typography.body14)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
        }
        .frame(width: tileWidth, alignment: .leading)
        .background(colors.sidebarBackground)
        .clipShape(theme.shapes.control)
        .contentShape(theme.shapes.control)
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.default, onOpen)
    }
}

/// A button of a file's mask: as wide as the tile, its label at the start.
private struct MaskButton: View {
    let label: String
    let onClick: () -> Void
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Button(action: onClick) {
            Text(label)
                .foregroundStyle(theme.colors.accent)
                .font(theme.typography.body13)
                .lineLimit(2)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.clickable)
    }
}

/// AuFile::enter_rename_mode(): the name before its first dot, to give another, with why it is refused.
///
/// iOS: AlertDialog with a field, as iOS shows one: a sheet, shown while
/// `file` is set, with Cancel and OK in its bar.
private struct RenameDialog: ViewModifier {
    let file: AuxiliaryFile?
    let error: [OrcaText]?
    let onRename: (String) -> Void
    let onCancel: () -> Void

    func body(content: Content) -> some View {
        content.dialogSheet(value: file, onDismissRequest: onCancel) { file in
            // remember(file)
            RenameContent(file: file, error: error, onRename: onRename, onCancel: onCancel)
                .id(file)
        }
    }
}

private extension View {
    /// RenameDialog while `file` is set.
    func renameDialog(file: AuxiliaryFile?, error: [OrcaText]?, onRename: @escaping (String) -> Void, onCancel: @escaping () -> Void) -> some View {
        modifier(RenameDialog(file: file, error: error, onRename: onRename, onCancel: onCancel))
    }
}

private struct RenameContent: View {
    let error: [OrcaText]?
    let onRename: (String) -> Void
    let onCancel: () -> Void
    @State private var name: String
    @Environment(\.orcaCatalog) private var catalog
    @Environment(\.orcaTheme) private var theme

    init(file: AuxiliaryFile, error: [OrcaText]?, onRename: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self.error = error
        self.onRename = onRename
        self.onCancel = onCancel
        _name = State(initialValue: file.name.substringBefore("."))
    }

    var body: some View {
        let colors = theme.colors
        DialogSheet(
            catalog.translate("Rename"),
            dismiss: DialogButton(catalog.translate("Cancel"), action: onCancel),
            confirm: DialogButton(catalog.translate("OK")) { onRename(name) }
        ) {
            VStack(alignment: .leading, spacing: 8) {
                OrcaTextField(name, onValueChange: { name = $0 })
                if let error {
                    Text(catalog.format(error))
                        .foregroundStyle(colors.error)
                        .font(theme.typography.body13)
                }
            }
        }
    }
}

/// A picture of the project, read from its file, the size the view asks.
private struct FileImage: View {
    let file: AuxiliaryFile
    let scale: ContentMode
    /// produceState(null, file.path): the picture read last, until the next is read.
    @State private var bitmap: UIImage?

    var body: some View {
        Group {
            if let bitmap {
                Image(uiImage: bitmap)
                    .resizable()
                    .aspectRatio(contentMode: scale)
                    .accessibilityLabel(file.name)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .task(id: file.path) {
            let path = file.path.value
            // Dispatchers.IO
            let decoded = await Task.detached { decodePicture(path) }.value
            if Task.isCancelled { return }
            bitmap = decoded
        }
    }
}

/// The page shows the description as HTML (html_decode()), its lines kept (convert_newlines_to_br()).
private func htmlText(_ html: String) -> AttributedString { Html.annotated(html.replacingOccurrences(of: "\n", with: "<br>")) }

/// ShowModelInfo(): the licence's badge; none for one it does not know.
///
/// iOS: R.drawable.project_<name>, in Resources/ProjectImages.xcassets.
private func licenceBadge(_ license: String) -> String? {
    switch license.uppercased() {
    case "CC0": "project_cc_zero"
    case "BY": "project_by"
    case "BY-SA": "project_by_sa"
    case "BY-ND": "project_by_nd"
    case "BY-NC": "project_by_nc"
    case "BY-NC-SA": "project_by_nc_sa"
    case "BY-NC-ND": "project_by_nc_nd"
    default: nil
    }
}

/// AuFile::AuFile(): the placeholder of a file that is not a picture.
private func placeholderOf(_ folder: AuxiliaryFolder, _ file: AuxiliaryFile) -> OrcaIconName {
    let `extension` = file.name.substringAfterLast(".", "")
    return if folder == .billOfMaterials && (`extension` == "xls" || `extension` == "xlsx") {
        .placeholderExcel
    } else if folder == .billOfMaterials && `extension` == "pdf" {
        .placeholderPdf
    } else if folder == .assemblyGuide {
        .placeholderPdf
    } else {
        .placeholderTxt
    }
}

/// ConstructFileHtml()'s tails.
private let imageTails: Set<String> = ["jpg", "jpeg", "bmp", "gif", "svg", "png"]
private let excelTails: Set<String> = ["xlsx", "xlsm", "xlsb", "csv", "xls", "xltx", "xltm", "xlt", "xlam", "xla"]
private let pdfTails: Set<String> = ["pdf", "fdf", "xfdf", "xdp", "ppdf", "ofd"]

/// on_import_file()'s wildcards, as the document picker's types.
private let mimeTypes: LinkedHashMap<AuxiliaryFolder, [String]> = [
    .modelPictures: ["image/png", "image/jpeg", "image/bmp", "image/x-ms-bmp"],
    .billOfMaterials: [
        "application/vnd.ms-excel",
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "application/pdf",
    ],
    .assemblyGuide: ["application/pdf"],
    .others: ["text/plain"],
]

private let tileWidth: CGFloat = 150
private let coverColor = Color(.sRGB, red: 0, green: Double(0x96) / 255, blue: Double(0x88) / 255)
private let tileHeight: CGFloat = 170
private let maxPicture = 1024

// MARK: - iOS

/// The coordinate space of the page's column, which a section's top is measured in (positionInParent()).
private let pageColumn = "pageColumn"

/// The scrim of Compose's Dialog: the window behind it dimmed by Android's backgroundDimAmount.
private let dialogScrim = Color.black.opacity(0.6)

/// Text(htmlText(html)) of the page's text colour and style: the links take
/// the text's colour, as the Android version draws them without a style of
/// their own, and open in the browser when touched.
private struct HtmlDescription: View {
    let html: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Text(htmlText(html))
            .foregroundStyle(theme.colors.text)
            .font(theme.typography.body14)
            .tint(theme.colors.text)
    }
}

/// painterResource() of a drawable-nodpi picture without a size: drawn at its
/// size in pixels, as Android draws a picture its density does not scale.
private struct NodpiPicture: View {
    let name: String
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        if let picture = UIImage(named: name, in: .module, with: nil) {
            Image(uiImage: picture)
                .resizable()
                .frame(width: picture.size.width * picture.scale / displayScale, height: picture.size.height * picture.scale / displayScale)
                .accessibilityHidden(true)
        }
    }
}

/// The document picker's types of a launch's MIME types.
private func contentTypes(_ mimeTypes: [String]) -> [UTType] {
    mimeTypes.compactMap { UTType(mimeType: $0) }
}

/// BitmapFactory.decodeFile() of the picture at `path`, sampled down by a
/// power of two while both its sides stay at least MAX_PICTURE: ImageIO's
/// thumbnail of that size, which, as BitmapFactory, leaves the picture's
/// orientation (EXIF) unapplied. Nil for a file that holds no picture ImageIO
/// reads.
private func decodePicture(_ path: String) -> UIImage? {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? Int,
          let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
    // Pictures are kept far smaller than cameras take them.
    var sample = 1
    while width / (sample * 2) >= maxPicture && height / (sample * 2) >= maxPicture { sample *= 2 }
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: max(width, height) / sample,
        kCGImageSourceShouldCacheImmediately: true,
    ]
    guard let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
    return UIImage(cgImage: picture)
}

private extension String {
    /// Kotlin's substringAfterLast(delimiter, missingDelimiterValue).
    func substringAfterLast(_ delimiter: Unicode.Scalar, _ missingDelimiterValue: String) -> String {
        guard let index = unicodeScalars.lastIndex(of: delimiter) else { return missingDelimiterValue }
        return String(unicodeScalars[unicodeScalars.index(after: index)...])
    }

    /// Kotlin's substringBefore(delimiter): the whole text without one.
    func substringBefore(_ delimiter: Unicode.Scalar) -> String {
        guard let index = unicodeScalars.firstIndex(of: delimiter) else { return self }
        return String(unicodeScalars[..<index])
    }
}

/// AnnotatedString.fromHtml(): Android's Html.fromHtml() in its compact mode
/// reads the text, and Compose keeps its spans. Here the same reading of the
/// tags whose meaning Compose keeps: the text between the tags with its
/// entities decoded and its spaces and line feeds collapsed into one space;
/// a line break for <br>, and before and after a block (p, div, ul, li,
/// blockquote, h1 to h6) where the text does not end with one already; bold
/// for b, strong and the headings, italic for i, em, cite and dfn, underline
/// for u, strikethrough for s, strike and del, and the link of a's href.
/// Other tags are left out; their text stays.
private enum Html {
    static func annotated(_ html: String) -> AttributedString {
        let scalars = Array(html.unicodeScalars)
        var builder = Builder()
        var text = String.UnicodeScalarView()
        var index = 0
        while index < scalars.count {
            if scalars[index] == "<", let tag = tag(scalars, index) {
                builder.characters(decodeEntities(String(text)))
                text.removeAll()
                builder.handle(tag)
                index = tag.end
            } else {
                text.append(scalars[index])
                index += 1
            }
        }
        builder.characters(decodeEntities(String(text)))
        return builder.result
    }

    /// A tag at `start`, or a comment or declaration (name "!"); nil where `<` starts none, which stays text.
    private static func tag(_ scalars: [Unicode.Scalar], _ start: Int) -> Tag? {
        var index = start + 1
        guard index < scalars.count else { return nil }
        if scalars[index] == "!" {
            // A comment ends with "-->", a declaration such as <!DOCTYPE html> with ">".
            let comment = index + 2 < scalars.count && scalars[index + 1] == "-" && scalars[index + 2] == "-"
            var end = comment ? index + 3 : index + 1
            while end < scalars.count {
                if scalars[end] == ">" && (!comment || (end >= index + 5 && scalars[end - 1] == "-" && scalars[end - 2] == "-")) {
                    return Tag(name: "!", closing: false, attributes: [:], end: end + 1)
                }
                end += 1
            }
            return nil
        }
        let closing = scalars[index] == "/"
        if closing { index += 1 }
        guard index < scalars.count, scalars[index].isASCIILetter else { return nil }
        var name = ""
        while index < scalars.count, scalars[index].isASCIILetter || scalars[index].isASCIIDigit {
            name.unicodeScalars.append(scalars[index])
            index += 1
        }
        var attributes: [String: String] = [:]
        while index < scalars.count {
            let scalar = scalars[index]
            if scalar == ">" {
                return Tag(name: name.lowercased(), closing: closing, attributes: attributes, end: index + 1)
            }
            if scalar.properties.isWhitespace || scalar == "/" {
                index += 1
                continue
            }
            var attribute = ""
            while index < scalars.count, !scalars[index].properties.isWhitespace, !"=>/".unicodeScalars.contains(scalars[index]) {
                attribute.unicodeScalars.append(scalars[index])
                index += 1
            }
            if attribute.isEmpty {
                index += 1
                continue
            }
            while index < scalars.count, scalars[index].properties.isWhitespace { index += 1 }
            var value = ""
            if index < scalars.count, scalars[index] == "=" {
                index += 1
                while index < scalars.count, scalars[index].properties.isWhitespace { index += 1 }
                if index < scalars.count, scalars[index] == "\"" || scalars[index] == "'" {
                    let quote = scalars[index]
                    index += 1
                    while index < scalars.count, scalars[index] != quote {
                        value.unicodeScalars.append(scalars[index])
                        index += 1
                    }
                    index += 1
                } else {
                    while index < scalars.count, !scalars[index].properties.isWhitespace, scalars[index] != ">" {
                        value.unicodeScalars.append(scalars[index])
                        index += 1
                    }
                }
            }
            attributes[attribute.lowercased()] = decodeEntities(value)
        }
        return nil
    }

    /// The text with its character references and the common named ones decoded; an unknown one stays as it is.
    private static func decodeEntities(_ text: String) -> String {
        guard text.unicodeScalars.contains("&") else { return text }
        let scalars = Array(text.unicodeScalars)
        var result = String.UnicodeScalarView()
        var index = 0
        while index < scalars.count {
            if scalars[index] == "&", let end = scalars[index...].prefix(12).firstIndex(of: ";") {
                let reference = String(String.UnicodeScalarView(scalars[(index + 1)..<end]))
                var decoded: Unicode.Scalar?
                if reference.hasPrefix("#x") || reference.hasPrefix("#X") {
                    decoded = UInt32(reference.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init)
                } else if reference.hasPrefix("#") {
                    decoded = UInt32(reference.dropFirst(), radix: 10).flatMap(Unicode.Scalar.init)
                } else {
                    decoded = namedEntities[reference]
                }
                if let decoded {
                    result.append(decoded)
                    index = end + 1
                    continue
                }
            }
            result.append(scalars[index])
            index += 1
        }
        return String(result)
    }

    private static let namedEntities: [String: Unicode.Scalar] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
        "copy": "\u{00A9}", "reg": "\u{00AE}", "trade": "\u{2122}", "deg": "\u{00B0}", "times": "\u{00D7}",
        "middot": "\u{00B7}", "bull": "\u{2022}", "hellip": "\u{2026}", "ndash": "\u{2013}", "mdash": "\u{2014}",
        "lsquo": "\u{2018}", "rsquo": "\u{2019}", "ldquo": "\u{201C}", "rdquo": "\u{201D}", "euro": "\u{20AC}",
    ]

    private struct Tag {
        var name: String
        var closing: Bool
        var attributes: [String: String]
        /// Where the text after the tag starts.
        var end: Int
    }

    /// HtmlToSpannedConverter: the text so far, and the tags open over it.
    private struct Builder {
        var result = AttributedString()
        /// The last character of the text so far, for the spaces and line breaks after it.
        private var last: Unicode.Scalar?
        private var bold = 0
        private var italic = 0
        private var underline = 0
        private var strikethrough = 0
        private var links: [URL?] = []

        /// handleCharacters(): a space or a line feed is one space, where the text does not end with either already.
        mutating func characters(_ text: String) {
            var run = String.UnicodeScalarView()
            for scalar in text.unicodeScalars {
                if scalar == " " || scalar == "\n" {
                    let previous = run.last ?? last ?? "\n"
                    if previous != " " && previous != "\n" { run.append(" ") }
                } else {
                    run.append(scalar)
                }
            }
            append(String(run))
        }

        mutating func handle(_ tag: Tag) {
            switch tag.name {
            case "br":
                if !tag.closing { append("\n") }
            case "p", "div", "ul", "li", "blockquote":
                newlines()
            case "h1", "h2", "h3", "h4", "h5", "h6":
                // startHeading() and endHeading(): the block, its text bold.
                if tag.closing {
                    bold = max(0, bold - 1)
                    newlines()
                } else {
                    newlines()
                    bold += 1
                }
            case "b", "strong":
                bold = max(0, bold + (tag.closing ? -1 : 1))
            case "i", "em", "cite", "dfn":
                italic = max(0, italic + (tag.closing ? -1 : 1))
            case "u":
                underline = max(0, underline + (tag.closing ? -1 : 1))
            case "s", "strike", "del":
                strikethrough = max(0, strikethrough + (tag.closing ? -1 : 1))
            case "a":
                if tag.closing {
                    _ = links.popLast()
                } else {
                    links.append(tag.attributes["href"].flatMap { URL(string: $0) })
                }
            default:
                break
            }
        }

        /// appendNewlines(text, 1): a line break unless the text is empty or ends with one.
        private mutating func newlines() {
            if last != nil && last != "\n" { append("\n") }
        }

        private mutating func append(_ text: String) {
            guard let end = text.unicodeScalars.last else { return }
            var piece = AttributedString(text)
            var intent: InlinePresentationIntent = []
            if bold > 0 { intent.insert(.stronglyEmphasized) }
            if italic > 0 { intent.insert(.emphasized) }
            if !intent.isEmpty { piece.inlinePresentationIntent = intent }
            if underline > 0 { piece.underlineStyle = .single }
            if strikethrough > 0 { piece.strikethroughStyle = .single }
            if let link = links.last ?? nil { piece.link = link }
            result += piece
            last = end
        }
    }
}

private extension Unicode.Scalar {
    var isASCIILetter: Bool { (0x41...0x5A).contains(value) || (0x61...0x7A).contains(value) }

    var isASCIIDigit: Bool { (0x30...0x39).contains(value) }
}
