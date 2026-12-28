//
//  TypeEdgeMaskPBT+MonotoneExamples.swift
//  SwiftStatsCoreTests
//
//  Examples of `droppingOccurrencesOnlyRemoves` (M7b, design §5.1, §5.2):
//  a recording with nothing dropped is itself; one drop in each; the drop
//  of a qualifier's member, which adds a site bit, the one of where the
//  mention stands; and the drop the generator leaves out, an extension's
//  head, which adds a row. One more asks the site classes alone and not the
//  law: an enum case beside its type, whose loss would add a qualifier, and
//  neither recording has one. With meta-tests feeding planted defects' rows
//  to the law's second half.
//

@testable import SwiftStatsCore
import Testing

extension TypeEdgeMaskPBT {
    /// A fixed drop of each recording: one occurrence and one symbol.
    static let fixedDrops = IndexVariant.fixtures.indices.map { fixture in
        IndexVariant(fixture: fixture, edits: [
            IndexVariant.Edit(pick: dropPick, action: .drop),
            IndexVariant.Edit(pick: symbolPick, action: .dropSymbol)
        ])
    }

    /// The column of `Item` in the call `Shop.Item()` of the Coupling
    /// fixture's Bom.swift, on line 1 after a byte order mark. The other
    /// `Item` of the line is in a type.
    private static let calledItem = 56

    /// The coupling of `harness`'s recording as it is, and of the one
    /// without `drops`.
    private static func dropping(
        _ drops: IndexDrops,
        from harness: TypeEdgeVariantHarness
    ) throws -> (original: IndexCoupling, variant: IndexCoupling) {
        let original = try harness.run(harness.source).coupling
        return (original, try harness.run(drops.applied(to: harness.source)).coupling)
    }

    @Test("a recording with nothing dropped is the original, and a fixed drop keeps the law", arguments: [0, 1])
    func uneditedIsTheOriginal(fixture: Int) throws {
        let harness = try TypeEdgeVariantHarness(IndexVariant.fixtures[fixture])
        defer { harness.remove() }
        let nothing = IndexDrops(places: [], symbols: [], skippedHeads: 0)
        let same = try Self.dropping(nothing, from: harness)
        let drops = Self.fixedDrops[fixture].drops(from: harness.source, keepsHeads: true)
        let fewer = try Self.dropping(drops, from: harness)

        #expect(same.variant.typeEdges.rows == same.original.typeEdges.rows)
        #expect(same.variant.types == same.original.types)
        #expect(Self.checkOnlyRemoves(same.variant, from: same.original))
        #expect(drops.places.isEmpty == false)
        #expect(Self.checkOnlyRemoves(fewer.variant, from: fewer.original))
        #expect(Self.checkMentionsGone(
            fewer.variant.typeEdges.rows,
            original: fewer.original.typeEdges.rows,
            dropped: drops.symbols
        ))
    }

    @Test("dropping the member of the call Shop.Item() makes its Shop plain, a bit the row hadn't")
    func droppingTheMemberUnqualifies() throws {
        let harness = try TypeEdgeVariantHarness(.coupling)
        defer { harness.remove() }
        let places = IndexVariant.references(in: harness.source).filter { place in
            guard harness.source.records[place.record]?.file.hasSuffix("/CouplingCore/Bom.swift") == true,
                  let occurrence = place.occurrence(in: harness.source) else {
                return false
            }
            return occurrence.line == 1 && occurrence.column == Self.calledItem
        }
        let drops = IndexDrops(places: Set(places), symbols: [], skippedHeads: 0)
        let found = try Self.dropping(drops, from: harness)
        let sites = { (coupling: IndexCoupling) in
            let row = coupling.typeEdges.rows.first { row in
                row.toType.typePath == "Shop" && row.file.hasSuffix("CouplingCore/Bom.swift")
            }
            return row?.mask.intersection(Self.siteBits)
        }

        #expect(places.count == 2)
        #expect(sites(found.original) == .siteQualifier)
        #expect(sites(found.variant) == [.siteQualifier, .sitePlain])
        #expect(Self.checkOnlyRemoves(found.variant, from: found.original))
    }

    /// Erratum E17's words: a plain mention in an extension of the owner in
    /// another target sets `siteForeignPlain`, any other sets `sitePlain`.
    @Test("a lost qualifier's row gains only the plain site of where a mention stands")
    func gainedPlainSiteFollowsThePlace() {
        let type = TypeIdentity(module: "M", typePath: "T", typeFile: "")
        let row = { (from: TypeEdges.Referrer, mask: TypeEdgeMask) in
            TypeEdges.Row(toUsr: "s:T", toType: type, from: from, mask: mask, file: "f.swift", line: 1, column: 1)
        }
        let owner = TypeEdges.Referrer.owner(usr: "s:O", identity: type)
        let gained = { (from: TypeEdges.Referrer, placed: TypeEdgeMask, site: TypeEdgeMask) in
            let original = placed.union([.sameTarget, .typeMention, .siteQualifier])
            return Self.gains(row(from, original.union(site)), over: row(from, original))
        }
        let container = TypeEdges.Referrer.container("file:f.swift")

        #expect(gained(owner, .ownerTarget, .sitePlain).isEmpty)
        #expect(gained(owner, .foreignTarget, .siteForeignPlain).isEmpty)
        #expect(gained(container, [], .sitePlain).isEmpty)
        #expect(gained(owner, .ownerTarget, .siteForeignPlain) == ["a foreign plain site, with no reference abroad"])
        #expect(gained(container, [], .siteForeignPlain) == ["a foreign plain site, with no reference abroad"])
        #expect(gained(owner, .foreignTarget, .sitePlain) == ["a plain site at home, with no reference there"])
    }

    @Test("a pattern's base is plain beside its case, and a qualifier when only the type is filed at the case name")
    func droppingTheCaseQualifies() throws {
        let source = "func run() { do {} catch Failure.missing {} }"
        let filing = { (name: String, kind: Int, word: String) in
            ReferenceSiteTests.Filing(name: name, kind: kind, word: word, ordinal: 0)
        }
        let base = filing("Failure", IndexSymbolKind.enum, "Failure")
        let again = filing("Failure", IndexSymbolKind.enum, "missing")
        let enumCase = filing("missing", IndexSymbolKind.enumConstant, "missing")

        #expect(try ReferenceSiteTests.sites(of: [base], in: source, filed: [base, again, enumCase]) == [.plain])
        #expect(try ReferenceSiteTests.sites(of: [base], in: source, filed: [base, again]) == [.qualifier])
    }

    @Test("dropping an extension's head adds a row, so the generator keeps heads")
    func droppingAHeadAdds() throws {
        let harness = try TypeEdgeVariantHarness(.coupling)
        defer { harness.remove() }
        let heads = IndexVariant.references(in: harness.source).filter { place in
            place.occurrence(in: harness.source)?.isExtensionHead ?? false
        }
        let found = try Self.dropping(
            IndexDrops(places: Set(heads), symbols: [], skippedHeads: 0),
            from: harness
        )

        PlantedDefect.expectDetected("an extension's head dropped", sourceLocation: #_sourceLocation) {
            Self.checkOnlyRemoves(found.variant, from: found.original)
        }
    }

    @Test("a planted defect's rows fail the law for a dropped type")
    func dropDefectsDetected() {
        let type = TypeIdentity(module: "M", typePath: "T", typeFile: "")
        let row = { (from: String, mask: TypeEdgeMask) in
            TypeEdges.Row(
                toUsr: "s:T",
                toType: type,
                from: .owner(usr: from, identity: type),
                mask: mask.union([.edge, .sameTarget, .ownerTarget]),
                file: "f.swift",
                line: 1,
                column: 1
            )
        }
        let original = [row("s:A", [.typeMention, .sitePlain]), row("s:B", [.typeMention, .sitePlain, .member])]
        let gone = { (rows: [TypeEdges.Row]) in
            Self.checkMentionsGone(rows, original: original, dropped: ["s:T"])
        }

        #expect(gone([row("s:B", .member)]))
        PlantedDefect.expectDetected("a row kept after its last reference", sourceLocation: #_sourceLocation) {
            gone([row("s:A", []), row("s:B", .member)])
        }
        PlantedDefect.expectDetected("a type mention left behind", sourceLocation: #_sourceLocation) {
            gone([row("s:B", [.typeMention, .member])])
        }
    }
}
