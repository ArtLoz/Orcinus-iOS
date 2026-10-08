// Port of :feature:about navigation/AboutNavigation.kt of the Android version.

import CoreModel
import SwiftUI

/// The About page: version, license, source code, and credits.
public struct AboutNavKey: Hashable, Sendable, Codable {
    public init() {}
}

/// OrcaSlicer's Troubleshoot Center, which its Help menu opens beside About.
public struct TroubleshootNavKey: Hashable, Sendable, Codable {
    public init() {}
}

/// OrcaSlicer's Network Test, which its Help menu and the Preferences open.
public struct NetworkTestNavKey: Hashable, Sendable, Codable {
    public init() {}
}

struct ThirdPartyNavKey: Hashable, Sendable, Codable {}

struct ComponentNoticeNavKey: Hashable, Sendable, Codable {
    var componentId: String
}

struct LicenseNavKey: Hashable, Sendable, Codable {
    var licenseId: String
}

/// iOS: the NavKey of a page of aboutEntries in the app's back stack.
/// Navigation 3's back stack holds any NavKey and finds the entry of a key by
/// its type; the app's NavigationStack holds keys of one type, so the pages
/// registered here share this one: the app pushes the key of the page it
/// opens (`AboutEntryKey(AboutNavKey())`, the Troubleshoot Center's, the
/// Network Test's), and onNavigate hands it the keys of the pages they open,
/// whose own keys stay internal, as in Kotlin.
public struct AboutEntryKey: Hashable, Sendable {
    enum Key: Hashable, Sendable {
        case about(AboutNavKey)
        case troubleshoot(TroubleshootNavKey)
        case networkTest(NetworkTestNavKey)
        case thirdParty(ThirdPartyNavKey)
        case componentNotice(ComponentNoticeNavKey)
        case license(LicenseNavKey)
    }

    let key: Key

    public init(_ key: AboutNavKey) {
        self.key = .about(key)
    }

    public init(_ key: TroubleshootNavKey) {
        self.key = .troubleshoot(key)
    }

    public init(_ key: NetworkTestNavKey) {
        self.key = .networkTest(key)
    }

    init(_ key: Key) {
        self.key = key
    }
}

/// View models of the About pages, built from the app's dependencies.
@MainActor
public protocol AboutViewModelFactory {
    func thirdPartyViewModel() -> ThirdPartyViewModel

    func componentNoticeViewModel(id: ComponentId) -> NoticeViewModel

    func licenseNoticeViewModel(id: LicenseId) -> NoticeViewModel

    func troubleshootViewModel() -> TroubleshootViewModel

    func networkTestViewModel() -> NetworkTestViewModel
}

/// Registers the About page, the license pages it opens, the Troubleshoot
/// Center and the Network Test. [logo] draws the app icon; [onNavigate] pushes
/// a page and [onBack] closes the current one.
///
/// iOS: the page of `key`, which the app's navigationDestination draws for an
/// AboutEntryKey of its back stack, as Navigation 3 draws the entry of a key.
/// The view model of a page is made the first time the page is drawn and goes
/// with the page, as the entry's ViewModelStore keeps it. The navigation
/// bar's back button and gesture close a page; `onBack` closes the
/// Troubleshoot Center from its save question. Every page covers the
/// workspace, which stays alive under it, so the Troubleshoot Center and the
/// Network Test need no overlayPageMetadata.
@MainActor
public func aboutEntries<Logo: View>(
    _ key: AboutEntryKey,
    appInfo: AppInfo,
    viewModels: any AboutViewModelFactory,
    @ViewBuilder logo: @escaping () -> Logo,
    onNavigate: @escaping (AboutEntryKey) -> Void,
    onBack: @escaping () -> Void
) -> some View {
    AboutEntry(entryKey: key, appInfo: appInfo, viewModels: viewModels, logo: logo, onNavigate: onNavigate, onBack: onBack)
}

/// The entry of an AboutEntryKey: its page, with the view model its store keeps.
private struct AboutEntry<Logo: View>: View {
    let entryKey: AboutEntryKey
    let appInfo: AppInfo
    let viewModels: any AboutViewModelFactory
    let logo: () -> Logo
    let onNavigate: (AboutEntryKey) -> Void
    let onBack: () -> Void
    /// viewModel { }
    @State private var store = ViewModelStore()

    var body: some View {
        switch entryKey.key {
        case .about:
            AboutScreen(
                appInfo: appInfo,
                logo: logo,
                onOpenLicense: { onNavigate(AboutEntryKey(.license(LicenseNavKey(licenseId: $0.value)))) },
                onOpenThirdParty: { onNavigate(AboutEntryKey(.thirdParty(ThirdPartyNavKey()))) }
            )
        case .thirdParty:
            ThirdPartyRoute(
                viewModel: store.viewModel(entryKey) { viewModels.thirdPartyViewModel() },
                onOpenComponent: { onNavigate(AboutEntryKey(.componentNotice(ComponentNoticeNavKey(componentId: $0.value)))) }
            )
        case .componentNotice(let key):
            NoticeRoute(viewModel: store.viewModel(entryKey) { viewModels.componentNoticeViewModel(id: ComponentId(key.componentId)) })
        case .license(let key):
            NoticeRoute(viewModel: store.viewModel(entryKey) { viewModels.licenseNoticeViewModel(id: LicenseId(key.licenseId)) })
        case .troubleshoot:
            TroubleshootRoute(viewModel: store.viewModel(entryKey) { viewModels.troubleshootViewModel() }, logo: logo, onBack: onBack)
        case .networkTest:
            NetworkTestRoute(viewModel: store.viewModel(entryKey) { viewModels.networkTestViewModel() })
        }
    }
}

/// The ViewModelStore of an entry: the view model made the first time its key
/// asks for it, kept after; a view's @State keeps the store and drops it with the page.
@MainActor
private final class ViewModelStore {
    private var key: AboutEntryKey?
    private var made: AnyObject?

    func viewModel<ViewModel: AnyObject>(_ key: AboutEntryKey, _ create: () -> ViewModel) -> ViewModel {
        if self.key == key, let made = made as? ViewModel { return made }
        let viewModel = create()
        self.key = key
        made = viewModel
        return viewModel
    }
}
