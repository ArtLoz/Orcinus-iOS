import CoreModel

/// Port: the third-party components bundled with the app and the texts of their licenses.
public protocol NoticeCatalog: Sendable {
    func components() async -> [ThirdPartyComponent]

    func license(id: LicenseId) async -> License?
}

/// Every bundled component, ordered by name.
public final class GetThirdPartyComponentsUseCase: Sendable {
    private let catalog: any NoticeCatalog

    public init(catalog: any NoticeCatalog) {
        self.catalog = catalog
    }

    public func callAsFunction() async -> [ThirdPartyComponent] {
        await catalog.components().stableSorted { caseInsensitiveOrder($0.name, $1.name) < 0 }
    }
}

public final class GetThirdPartyComponentUseCase: Sendable {
    private let catalog: any NoticeCatalog

    public init(catalog: any NoticeCatalog) {
        self.catalog = catalog
    }

    public func callAsFunction(_ id: ComponentId) async -> ThirdPartyComponent? {
        await catalog.components().first { $0.id == id }
    }
}

public final class GetLicenseUseCase: Sendable {
    private let catalog: any NoticeCatalog

    public init(catalog: any NoticeCatalog) {
        self.catalog = catalog
    }

    public func callAsFunction(_ id: LicenseId) async -> License? { await catalog.license(id: id) }
}

// String.CASE_INSENSITIVE_ORDER, which Swift has not: the UTF-16 units
// compared as they are, then by their upper case, then by its lower case.
private func caseInsensitiveOrder(_ lhs: String, _ rhs: String) -> Int {
    let left = Array(lhs.utf16)
    let right = Array(rhs.utf16)
    for (c1, c2) in zip(left, right) where c1 != c2 {
        let u1 = upperCase(c1)
        let u2 = upperCase(c2)
        if u1 != u2 {
            let l1 = lowerCase(u1)
            let l2 = lowerCase(u2)
            if l1 != l2 { return Int(l1) - Int(l2) }
        }
    }
    return left.count - right.count
}

// Character.toUpperCase(char) and toLowerCase(char): a unit's own case
// mapping, when it is one unit; a surrogate stays as it is.
private func upperCase(_ unit: UTF16.CodeUnit) -> UTF16.CodeUnit {
    guard let scalar = Unicode.Scalar(unit) else { return unit }
    return singleUnit(scalar.properties.uppercaseMapping) ?? unit
}

private func lowerCase(_ unit: UTF16.CodeUnit) -> UTF16.CodeUnit {
    guard let scalar = Unicode.Scalar(unit) else { return unit }
    return singleUnit(scalar.properties.lowercaseMapping) ?? unit
}

private func singleUnit(_ text: String) -> UTF16.CodeUnit? {
    let units = Array(text.utf16)
    return units.count == 1 ? units[0] : nil
}
