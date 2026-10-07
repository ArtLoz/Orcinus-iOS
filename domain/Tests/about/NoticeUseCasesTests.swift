import CoreModel
import Domain
import Testing

@Suite struct NoticeUseCasesTests {
    private let agpl = License(id: LicenseId("AGPL-3.0-only"), name: "GNU Affero General Public License v3.0", url: nil, text: "text")
    private var catalog: Catalog {
        Catalog(agpl: agpl, components: [component("native:qhull", "Qhull"), component("native:boost", "boost"), component("native:admesh", "ADMesh")])
    }

    @Test func componentsAreOrderedByNameIgnoringCase() async {
        #expect(await GetThirdPartyComponentsUseCase(catalog: catalog)().map(\.name) == ["ADMesh", "boost", "Qhull"])
    }

    @Test func componentIsFoundById() async {
        #expect(await GetThirdPartyComponentUseCase(catalog: catalog)(ComponentId("native:qhull"))?.name == "Qhull")
        #expect(await GetThirdPartyComponentUseCase(catalog: catalog)(ComponentId("native:missing")) == nil)
    }

    @Test func licenseIsFoundById() async {
        #expect(await GetLicenseUseCase(catalog: catalog)(LicenseId("AGPL-3.0-only")) == agpl)
        #expect(await GetLicenseUseCase(catalog: catalog)(LicenseId("MIT")) == nil)
    }

    private func component(_ id: String, _ name: String) -> ThirdPartyComponent {
        ThirdPartyComponent(id: ComponentId(id), name: name, version: nil, description: nil, website: nil, licenses: [agpl])
    }
}

/// The Kotlin test's object of NoticeCatalog.
private final class Catalog: NoticeCatalog, @unchecked Sendable {
    let agpl: License
    let components: [ThirdPartyComponent]

    init(agpl: License, components: [ThirdPartyComponent]) {
        self.agpl = agpl
        self.components = components
    }

    func components() async -> [ThirdPartyComponent] { components }

    func license(id: LicenseId) async -> License? { agpl.id == id ? agpl : nil }
}
