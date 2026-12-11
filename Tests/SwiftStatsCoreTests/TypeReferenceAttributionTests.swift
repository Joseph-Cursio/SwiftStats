//
//  TypeReferenceAttributionTests.swift
//  SwiftStatsCoreTests
//
//  The type references credited to each stored edge (M7b, design §2.4,
//  §9.2; step 4): `Archive → Ledger` spelled only through a typealias,
//  `Self` and qualified spellings not counted as aliases, an edge's first
//  position (the byte-order-mark file's line 1 among them), a declaration
//  reference in an extension in another file placed in that file, a
//  reference two candidate ranges hold credited without a position, and
//  a reference in a nested type's method credited from the innermost
//  type. This file imports SwiftCodeMetrics, so it spells none of the
//  four names both modules declare.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// The type references credited to each stored edge.
@Suite("Type reference attribution")
struct TypeReferenceAttributionTests {
    /// The fixture's stored edge from `source` to `target`, both in
    /// `module`.
    private static func edge(
        _ source: String,
        _ target: String,
        in module: String = "CouplingCore"
    ) throws -> SyntaxTypeEdge {
        let report = try SyntaxTypeJoinTests.fixture().report
        return try #require(report.typeEdges.first { edge in
            edge.source.module == module && edge.source.typePath == source && edge.target.typePath == target
        })
    }

    @Test("Archive's Ledger is spelled only through a typealias; Registry's typealias names it")
    func aliasOnly() throws {
        let archive = try Self.edge("Archive", "Ledger")
        let registry = try Self.edge("Registry", "Ledger")

        #expect(archive.references == 1)
        #expect(archive.aliasOnly)
        #expect(archive.kinds == [.storedProperty])
        #expect(registry.aliasOnly == false)
        #expect(registry.kinds == [.typeAlias])
        let report = try SyntaxTypeJoinTests.fixture().report
        #expect(report.typeEdges.count(where: \.aliasOnly) == 1)
    }

    @Test("Self, the type's own name and a qualified spelling aren't aliases; another name is")
    func aliasSpelling() {
        #expect(TypeReferenceAttribution.spellsThroughAlias("Self", name: "Ledger") == false)
        #expect(TypeReferenceAttribution.spellsThroughAlias("Ledger", name: "Ledger") == false)
        #expect(TypeReferenceAttribution.spellsThroughAlias("CouplingCore.Ledger", name: "Ledger") == false)
        #expect(TypeReferenceAttribution.spellsThroughAlias("Shop.Item", name: "Item") == false)
        #expect(TypeReferenceAttribution.spellsThroughAlias("Entries", name: "Ledger"))
        #expect(TypeReferenceAttribution.spellsThroughAlias("Ledger.", name: "Ledger"))
    }

    @Test("an edge's position is its first reference by file, then offset, line 1 of a BOM file included")
    func firstPosition() throws {
        let bom = try Self.edge("BOMType", "Shop.Item")
        let gadget = try Self.edge("Receivers", "Gadget")
        let config = try Self.edge("SharedState", "Config")

        #expect([bom.file, gadget.file] == ["Sources/CouplingCore/Bom.swift", "Sources/CouplingCore/Receivers.swift"])
        #expect([bom.line, gadget.line, config.line] == [1, 16, 56])
        #expect([bom.references, gadget.references, config.references] == [2, 3, 7])
        #expect(config.targetClass == .namespace)
        let report = try SyntaxTypeJoinTests.fixture().report
        #expect(report.typeEdges.allSatisfy { $0.references > 0 && $0.file != nil && $0.line != nil })
    }

    @Test("a declaration reference in an extension in another file is placed in that file")
    func extensionInAnotherFile() throws {
        let harness = try SyntaxCouplingHarness.files([
            (name: "Alpha.swift", source: "struct Alpha {}\n\nprotocol Marker {}\n"),
            (name: "Conformance.swift", source: "// Alpha's conformance.\n\nextension Alpha: Marker {}\n")
        ])
        let built = harness.built()
        let edge = try #require(built.report.typeEdges.first)

        #expect(built.report.typeEdges.count == 1)
        #expect(edge.source.typePath == "Alpha")
        #expect(edge.target.typePath == "Marker")
        #expect(edge.kinds == [.conformance])
        #expect(edge.targetClass == .protocolType)
        #expect(edge.references == 1)
        #expect(edge.file == "Sources/Lib/Conformance.swift")
        #expect(edge.line == 3)
        #expect(built.warnings.isEmpty)
    }

    @Test("a declaration reference two candidate ranges hold is credited without a position")
    func twoCandidates() throws {
        let source = "struct Alpha {}\n\nprotocol Marker {}\n\nextension Alpha: Marker {}\n"
        var harness = try SyntaxCouplingHarness.single(source)
        let placed = harness.built()
        harness.editAnalysis(of: "Lib") { analysis in
            for index in analysis.types.indices where analysis.types[index].key.path == ["Alpha"] {
                analysis.types[index].extensions += analysis.types[index].extensions
            }
        }
        let built = harness.built()
        let edge = try #require(built.report.typeEdges.first)

        #expect(placed.report.typeEdges.first?.line == 5)
        #expect(edge.references == 1)
        #expect(edge.file == nil)
        #expect(edge.line == nil)
        #expect(edge.aliasOnly == false)
        // The second fact joins the same record, which keeps the first.
        #expect(built.warnings.isEmpty)
    }

    @Test("a reference in a nested type's method is credited from the innermost type holding it")
    func innermostSource() throws {
        let source = "struct Target {}\n\nstruct Outer {\n    struct Inner {\n        func make() -> Int {\n"
            + "            _ = Target()\n            return 0\n        }\n    }\n}\n"
        let report = try SyntaxCouplingHarness.single(source).built().report
        let inner = try #require(report.typeEdges.first { edge in
            edge.source.typePath == "Outer.Inner" && edge.target.typePath == "Target"
        })

        #expect(inner.references == 1)
        #expect(inner.file == "Sources/Lib/File.swift")
        #expect(inner.line == 6)
        #expect(report.typeEdges.contains { $0.source.typePath == "Outer" && $0.references > 0 } == false)
    }
}
