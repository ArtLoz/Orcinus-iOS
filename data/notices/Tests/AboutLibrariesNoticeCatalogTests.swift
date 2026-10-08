// Port of :data:notices AboutLibrariesNoticeCatalogTest.kt of the Android version.

import CoreModel
import DataNotices
import Synchronization
import Testing

@Suite struct AboutLibrariesNoticeCatalogTests {
    // The shape of the aboutlibraries.json the Gradle plugin generates.
    private let definitions = """
        {
          "libraries": [
            {
              "uniqueId": "native:orcaslicer",
              "artifactVersion": "2.4.2",
              "name": "OrcaSlicer",
              "description": "The slicing engine.",
              "website": "https://github.com/OrcaSlicer/OrcaSlicer",
              "developers": [{ "name": "SoftFever" }],
              "licenses": ["AGPL-3.0-only"]
            },
            {
              "uniqueId": "androidx.core:core",
              "artifactVersion": "1.19.0",
              "name": "Core",
              "description": "",
              "developers": [],
              "licenses": ["Apache-2.0"]
            }
          ],
          "licenses": {
            "AGPL-3.0-only": { "name": "GNU Affero General Public License v3.0", "url": "https://www.gnu.org/licenses/agpl-3.0.html", "content": "GNU AFFERO GENERAL PUBLIC LICENSE" },
            "Apache-2.0": { "name": "Apache License 2.0", "url": "https://www.apache.org/licenses/LICENSE-2.0" }
          }
        }
        """

    private let reads = Reads()
    private let catalog: AboutLibrariesNoticeCatalog

    init() {
        let definitions = definitions
        let reads = reads
        catalog = AboutLibrariesNoticeCatalog(readDefinitions: {
            reads.increment()
            return definitions
        })
    }

    @Test func mapsLibrariesAndTheirLicenses() async throws {
        let components = await catalog.components()

        let orca = try #require(components.only { $0.id == ComponentId("native:orcaslicer") })
        #expect(orca.name == "OrcaSlicer")
        #expect(orca.version == "2.4.2")
        #expect(try #require(orca.licenses.only).text == "GNU AFFERO GENERAL PUBLIC LICENSE")

        let core = try #require(components.only { $0.id == ComponentId("androidx.core:core") })
        #expect(core.description == nil)
        #expect(core.website == nil)
        #expect(try #require(core.licenses.only).text == nil)
    }

    @Test func findsLicenseByIdAndParsesOnce() async {
        #expect(await catalog.license(id: LicenseId("Apache-2.0"))?.name == "Apache License 2.0")
        #expect(await catalog.license(id: LicenseId("MIT")) == nil)
        _ = await catalog.components()
        #expect(reads.count == 1)
    }
}

/// The reads of the definitions: the Kotlin test's `reads`.
private final class Reads: Sendable {
    private let reads = Mutex(0)

    var count: Int { reads.withLock { $0 } }

    func increment() {
        reads.withLock { $0 += 1 }
    }
}

private extension Array {
    /// Kotlin's single(): the one element, nil when there is none or more than one.
    var only: Element? { count == 1 ? first : nil }

    /// Kotlin's single { }: the one element that matches, nil when none or more than one do.
    func only(_ predicate: (Element) -> Bool) -> Element? { filter(predicate).only }
}
