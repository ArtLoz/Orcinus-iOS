// Port of :feature:about AboutScreens.kt of the Android version.

import CoreDesignSystem
import CoreModel
import CoreUI
import SwiftUI

/// The About page, in the spirit of OrcaSlicer's About dialog. It also carries
/// the notices section 5 of the GNU AGPL asks an interactive program to show:
/// the copyright, the lack of warranty, the license and how to read it, and
/// where the source code is.
///
/// iOS: the navigation bar's back button and gesture close the page, as
/// Kotlin's `onBack` does (AboutPage).
struct AboutScreen<Logo: View>: View {
    let appInfo: AppInfo
    let logo: () -> Logo
    let onOpenLicense: (LicenseId) -> Void
    let onOpenThirdParty: () -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        let typography = theme.typography
        AboutPage(title: AboutStrings.aboutTitle) {
            VStack(spacing: 0) {
                logo()
                Text(appInfo.name)
                    .font(typography.head20)
                    .foregroundStyle(colors.text)
                    .padding(.top, 12)
                Text(AboutStrings.appVersion(appInfo.version))
                    .font(typography.body14)
                    .foregroundStyle(colors.textSide)
                Text(AboutStrings.appEngine(appInfo.orcaRelease))
                    .font(typography.body14)
                    .foregroundStyle(colors.textSide)
                Text(AboutStrings.appSummary)
                    .font(typography.body14)
                    .foregroundStyle(colors.text)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, 24)
            .pageContent()
            // The app's page in Google Play, which the Play app opens where it is installed: to rate
            // the app there, or to send the link to a friend through the app the user picks.
            // iOS: the App Store's page, which the App Store app opens.
            if let storeUrl = appInfo.storeUrl {
                OrcaListRow(AboutStrings.rateApp, onClick: { openInBrowser(openURL, storeUrl) }, details: AboutStrings.rateAppSummary)
                    .pageContent()
                OrcaListRow(AboutStrings.shareApp, onClick: { shareText("\(AboutStrings.shareAppText)\n\(storeUrl)") })
                    .pageContent()
            }

            SectionTitle(AboutStrings.sectionLicense)
            BodyText(AboutStrings.licenseNotice)
            OrcaListRow(AboutStrings.licenseText, onClick: { onOpenLicense(appInfo.license) })
                .pageContent()
            if let sourceUrl = appInfo.sourceUrl {
                OrcaListRow(AboutStrings.sourceCode, onClick: { openInBrowser(openURL, sourceUrl) }, details: sourceUrl)
                    .pageContent()
            }

            SectionTitle(AboutStrings.sectionCredits)
            BodyText(AboutStrings.credits)
            OrcaListRow(AboutStrings.thirdPartyTitle, onClick: onOpenThirdParty, details: AboutStrings.thirdPartySummary)
                .pageContent()
            BodyText(AboutStrings.disclaimer, secondary: true)
                .padding(.top, 12)
            BodyText(AboutStrings.appCopyright, secondary: true)
        }
    }
}

struct ThirdPartyRoute: View {
    let viewModel: ThirdPartyViewModel
    let onOpenComponent: (ComponentId) -> Void

    var body: some View {
        ThirdPartyScreen(state: viewModel.state, onOpenComponent: onOpenComponent)
    }
}

struct ThirdPartyScreen: View {
    let state: ThirdPartyUiState
    let onOpenComponent: (ComponentId) -> Void

    var body: some View {
        AboutPage(title: AboutStrings.thirdPartyTitle) {
            switch state {
            case .loading:
                Loading()
            case .ready(let ready):
                ForEach(ready.components, id: \.id.value) { component in
                    OrcaListRow(
                        component.name,
                        onClick: { onOpenComponent(component.id) },
                        details: [component.version, component.licenses.map(\.name).joined(separator: ", ").ifEmptyNil()]
                            .compactMap { $0 }
                            .joined(separator: " · ")
                    )
                    .pageContent()
                }
            }
        }
    }
}

struct NoticeRoute: View {
    let viewModel: NoticeViewModel

    var body: some View {
        NoticeScreen(state: viewModel.state)
    }
}

/// A component's notice or a license, with the full license texts.
struct NoticeScreen: View {
    let state: NoticeUiState
    @Environment(\.openURL) private var openURL

    var body: some View {
        let title = if case .ready(let ready) = state { ready.title } else { AboutStrings.thirdPartyTitle }
        AboutPage(title: title) {
            switch state {
            case .loading:
                Loading()
            case .missing:
                BodyText(AboutStrings.noticeMissing, secondary: true)
                    .padding(.top, 16)
            case .ready(let ready):
                if let version = ready.version {
                    BodyText(AboutStrings.componentVersion(version), secondary: true)
                        .padding(.top, 12)
                }
                if let description = ready.description {
                    BodyText(description)
                }
                if let website = ready.website {
                    OrcaLink(website, onClick: { openInBrowser(openURL, website) })
                        .padding(.horizontal, 16)
                        .pageContent()
                }
                ForEach(ready.licenses.indices, id: \.self) { index in
                    let license = ready.licenses[index]
                    // A license page already carries the license name as its title.
                    if license.name != ready.title {
                        SectionTitle(license.name)
                    }
                    if license.paragraphs.isEmpty, let url = license.url {
                        BodyText(AboutStrings.licenseLinkOnly(url))
                    }
                    // The page's LazyVStack needs ids unique across all its rows: with
                    // each license's paragraphs numbered from 0, a second license
                    // showed the first one's paragraphs (glad's after Apache's).
                    ForEach(license.paragraphs.indices.map { ParagraphId(license: index, paragraph: $0) }, id: \.self) { id in
                        BodyText(license.paragraphs[id.paragraph], small: true)
                    }
                }
            }
        }
    }

    /// A paragraph's row: the license it belongs to and its place in it.
    private struct ParagraphId: Hashable {
        let license: Int
        let paragraph: Int
    }
}

/// A page over the workspace: the title bar and a scrolling column that stays readable in a wide window.
///
/// iOS: OrcaPageTopBar is iOS's navigation bar in the tab bar's colours, as
/// the app's pages have it, whose back button and gesture close the page
/// where Kotlin's back button calls `onBack`; a page takes `onBack` only to
/// close itself, as the Troubleshoot Center's save question does. The column
/// keeps clear of the safe area, as Kotlin's safeDrawing insets keep it.
struct AboutPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        ScrollView {
            LazyVStack(alignment: .center, spacing: 0) {
                content
            }
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.window)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(colors.tabBar, for: .navigationBar)
        .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

extension View {
    /// Modifier.pageContent(): as wide as the page, up to OrcaPageWidth.text, the content from its start.
    func pageContent() -> some View {
        frame(maxWidth: OrcaPageWidth.text, alignment: .leading)
    }
}

struct SectionTitle: View {
    private let text: String
    @Environment(\.orcaTheme) private var theme

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(theme.typography.head15)
            .foregroundStyle(theme.colors.text)
            .padding(EdgeInsets(top: 24, leading: 16, bottom: 4, trailing: 16))
            .pageContent()
            .accessibilityAddTraits(.isHeader)
    }
}

/// iOS: Kotlin's `modifier`, which goes around the text's column, is a modifier after it.
struct BodyText: View {
    private let text: String
    private let secondary: Bool
    private let small: Bool
    @Environment(\.orcaTheme) private var theme

    init(_ text: String, secondary: Bool = false, small: Bool = false) {
        self.text = text
        self.secondary = secondary
        self.small = small
    }

    var body: some View {
        Text(text)
            .font(small || secondary ? theme.typography.body13 : theme.typography.body14)
            .foregroundStyle(secondary ? theme.colors.textSide : theme.colors.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .pageContent()
    }
}

struct Loading: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        ProgressView()
            .tint(theme.colors.accent)
            .frame(maxWidth: .infinity)
            .padding(32)
    }
}

private extension String {
    /// Kotlin's ifEmpty { null }.
    func ifEmptyNil() -> String? {
        isEmpty ? nil : self
    }
}

private let previewAppInfo = AppInfo(
    name: "Orcinus",
    version: "0.1.0",
    orcaRelease: "2.4.2",
    sourceUrl: "https://example.org/orcinus",
    license: LicenseId("AGPL-3.0-only"),
    // The App Store's page of an app, by the number Apple gives it.
    storeUrl: "https://apps.apple.com/app/id0000000000"
)

#Preview("About", traits: .fixedLayout(width: 400, height: 900)) {
    NavigationStack {
        AboutScreen(appInfo: previewAppInfo, logo: { EmptyView() }, onOpenLicense: { _ in }, onOpenThirdParty: {})
    }
    .orcinusTheme(darkTheme: false)
}

#Preview("About dark", traits: .fixedLayout(width: 400, height: 900)) {
    NavigationStack {
        AboutScreen(appInfo: previewAppInfo, logo: { EmptyView() }, onOpenLicense: { _ in }, onOpenThirdParty: {})
    }
    .orcinusTheme(darkTheme: true)
}

#Preview("Notice", traits: .fixedLayout(width: 400, height: 700)) {
    NavigationStack {
        NoticeScreen(
            state: .ready(
                NoticeUiState.Ready(
                    title: "Qhull",
                    version: "8.0.2",
                    website: "http://www.qhull.org",
                    licenses: [
                        LicenseTextUi(
                            name: "Qhull License",
                            url: nil,
                            paragraphs: licenseParagraphs("Qhull, Copyright (c) 1993-2020\n\nThis software includes Qhull from C.B. Barber\nand The Geometry Center.")
                        ),
                    ]
                )
            )
        )
    }
    .orcinusTheme(darkTheme: false)
}
