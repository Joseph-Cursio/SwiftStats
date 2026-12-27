@testable import SwiftStatsCore
import Testing

/// Which files' imports the module edges and system modules count, on the
/// Index fixture's recorded index (`CouplingHarness`): every scanned file's,
/// one that changed during the scan too, and none of a file `excluded:`
/// leaves out, though the build compiles it (issue 54).
@Suite("The files module edges read")
struct ModuleEdgeFilesTests {
    /// The file that imports `IndexDepKit`, the only one.
    private static let importer = "Sources/IndexCore/Dependency.swift"
    /// `IndexApp`'s one file, which imports `IndexCore` and `index-support`.
    private static let app = "Sources/IndexApp/main.swift"

    /// The coupling of `harness`'s recording for a scan that left out the
    /// files at `excluded` and saw those at `changed` change while it ran.
    private static func coupling(
        _ harness: CouplingHarness,
        excluding excluded: Set<String>,
        changed: Set<String> = []
    ) -> IndexCoupling {
        let scan = harness.scan
        return IndexCoupling(
            snapshot: harness.snapshot,
            join: harness.input.join,
            scan: IndexAdapter.Scan(
                root: scan.root,
                records: scan.records.filter { excluded.contains($0.file) == false },
                types: scan.types.filter { excluded.contains($0.file) == false },
                files: scan.files.filter { excluded.contains($0.path) == false },
                targets: scan.targets,
                topLevelLines: scan.topLevelLines,
                fileScopedTypes: scan.fileScopedTypes,
                warnings: scan.warnings,
                parsed: scan.parsed
            ),
            joinable: harness.joinable.subtracting(excluded).subtracting(changed),
            packageTargets: harness.packageTargets
        )
    }

    /// `edges` as `<from> <to>`.
    private static func pairs(_ edges: [IndexModuleEdge]) -> [String] {
        edges.map { "\($0.fromModule) \($0.toModule)" }
    }

    @Test("a file left out by excluded: gives no edge, and every other file's edges stay as they were")
    func excludedImport() throws {
        let harness = try CouplingHarness()
        defer { harness.remove() }

        let edges = Self.coupling(harness, excluding: [Self.importer]).moduleEdges

        #expect(edges == harness.coupling.moduleEdges.filter { $0.toModule != "IndexDepKit" })
        #expect(edges.count == harness.coupling.moduleEdges.count - 1)
    }

    @Test("a target left out whole has no edge and no system module, but the edges of what imports it stay")
    func excludedTarget() throws {
        let harness = try CouplingHarness()
        defer { harness.remove() }
        let core = Set(harness.joinable.filter { $0.hasPrefix("Sources/IndexCore/") })
        let whole = harness.coupling

        let withoutApp = Self.coupling(harness, excluding: [Self.app])
        let withoutCore = Self.coupling(harness, excluding: core)

        #expect(whole.typeEdges.systemModules.contains { $0.module == "IndexApp" })
        #expect(withoutApp.typeEdges.systemModules == whole.typeEdges.systemModules.filter { $0.module != "IndexApp" })
        #expect(withoutApp.moduleEdges == whole.moduleEdges.filter { $0.fromModule != "IndexApp" })
        #expect(withoutCore.moduleEdges == whole.moduleEdges.filter { $0.fromModule != "IndexCore" })
        #expect(Self.pairs(withoutCore.moduleEdges).contains("IndexApp IndexCore"))
    }

    @Test("a file that changed during the scan keeps its imports, though its references aren't counted")
    func changedFile() throws {
        let harness = try CouplingHarness()
        defer { harness.remove() }

        let coupling = Self.coupling(harness, excluding: [], changed: [Self.app, Self.importer])

        let edges = coupling.moduleEdges
        #expect(edges.map(\.files) == harness.coupling.moduleEdges.map(\.files))
        #expect(Self.pairs(edges) == Self.pairs(harness.coupling.moduleEdges))
        #expect(edges.filter { $0.fromModule == "IndexApp" }.map(\.references) == [0, 0])
        #expect(coupling.typeEdges.systemModules == harness.coupling.typeEdges.systemModules)
    }
}
