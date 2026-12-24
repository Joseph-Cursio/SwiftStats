//
//  CrossCheckShapePBT+Fields.swift
//  SwiftStatsCoreTests
//
//  What every item of the cross-check's block says beside its kind (M7b,
//  design §6.2, §6.6): each field and each endpoint, against
//  `CrossCheckFieldsModel`. Several stored rows or edges under one pair of
//  keys are one item, so its fields are theirs combined: masks OR-ed, kinds
//  united, references summed, `aliasOnly` only when all are, and the first
//  place of those that have one. `mergedFacts()` has them by hand. Some
//  drawn rows have no place, which no scan gives, since SwiftStats places every
//  row: only those show an unplaced row taken for the first.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckShapePBT {
    /// What one stored syntax edge of `mergedFacts()` says.
    private struct Evidence {
        /// The edge's kind.
        let kind: String
        /// Whether a typealias alone spells it.
        let aliasOnly: Bool
        /// Its references.
        let references: Int
        /// The first one's line in `Free.swift`.
        let line: Int
    }

    /// The fields' base runs: the rarest required antecedent, a merged
    /// syntax edge whose first stored edge is in a later file, comes in 75
    /// of `CrossCheckFactsGenTests`' 1,000 draws, so 300 runs miss it with
    /// chance `(1 - 0.075)^300`, about 7 × 10⁻¹¹ (design D14's 10⁻⁶, which
    /// asks for 178); an edge merged from rows of two spellings comes in 94,
    /// the syntax edge whose first one is on a later line in 95, and the
    /// rest in 115 or more.
    static let fieldRuns = 300
    /// The antecedents the fields must reach: rows of two files, of one line
    /// and partly with no place, of an edge and of a referrer, and rows of
    /// two masks; syntax edges merged from two places, the first stored not
    /// the first in place, and with mixed `aliasOnly`; endpoints that are
    /// shared and local; an edge between a test target's own types; a cycle
    /// that overlaps one it shares no member with; a `package` edge to a
    /// target with no Swift source, which `cePackage` leaves out; a key held
    /// in two spellings, by the rows of one edge among others; and a
    /// container's description in two, by the rows of one referrer.
    static let fieldAntecedents = CrossCheckFactsGen.itemFieldLabels

    /// The line of `Audit.swift` both rows there are on, past that of the row
    /// in the later file.
    private static let auditLine = 5
    /// The columns of those rows: the one listed first, then the first one.
    private static let auditColumns = (listed: 8, first: 2)
    /// The line of the syntax edge stored first, past the other's.
    private static let storedFirstLine = 3
    /// The references of that edge.
    private static let storedFirstReferences = 2
    /// What each row of `Auditor` naming `Ledger` adds to the mask, and
    /// where: the first nowhere, and the first place neither the first nor
    /// the last of the others.
    private static let auditorRows: [(added: TypeEdgeMask, place: CrossCheckFactsGen.Place)] = [
        (.member, .init(file: nil, line: nil, column: nil)),
        ([.typeMention, .sitePlain], .init(file: "Audit.swift", line: auditLine, column: auditColumns.listed)),
        (.implicit, .init(file: "Audit.swift", line: auditLine, column: auditColumns.first)),
        ([.typeMention, .siteQualifier], .init(file: "Report.swift", line: 1, column: 1))
    ]
    /// What the edges of the two `Collector`s and of `Scratch` say.
    private static let localEvidence = [
        Evidence(kind: "stored_property", aliasOnly: true, references: storedFirstReferences, line: storedFirstLine),
        Evidence(kind: "signature", aliasOnly: false, references: 1, line: 1),
        Evidence(kind: "signature", aliasOnly: false, references: 1, line: 1)
    ]

    /// The items of `facts` by the fields model that `block` hasn't, and
    /// those it has and the model hasn't: empty when every item has the
    /// model's fields, each as often as the model lists it.
    static func fieldFailures(_ facts: CrossCheckReference.Facts, _ block: CrossCheckReport) -> [String] {
        let expected = CrossCheckFieldsModel.tally(CrossCheckFieldsModel.items(of: facts))
        let found = CrossCheckFieldsModel.tally(CrossCheckFieldsModel.items(of: block))
        guard found != expected else {
            return []
        }
        let limit = 2
        let sides = [("the fields model", expected, found), ("the block", found, expected)]
        return sides.flatMap { side, items, others in
            items.filter { others[$0.key] != $0.value }
                .map { PBTTrace.ascii("\($0.value) in \(side) alone: \($0.key)") }
                .sorted()
                .prefix(limit)
        }
    }

    /// Facts where several rows or edges are one item. `Auditor` names
    /// `Ledger` in the index alone, by `auditorRows`, and a container does by
    /// two rows. Two functions' local `Collector`s name it in the syntax
    /// alone, the one stored first on the later line, and so does one local
    /// `Scratch`. The test target's `Helper` names its `Stub`.
    static func mergedFacts() -> CrossCheckFacts {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let auditor = CrossCheckSamples.nominal("Core", "Auditor")
        let locals = [("Collector", "first"), ("Collector", "second"), ("Scratch", "third")].map { path, function in
            CrossCheckSamples.local("Core", path, in: "Core.\(function)()")
        }
        let helper = CrossCheckSamples.nominal("CoreTests", "Helper")
        let stub = CrossCheckSamples.nominal("CoreTests", "Stub")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addBoth(auditor)
        for type in locals + [helper, stub] {
            facts.addSyntax(type)
        }
        facts.typeEdges = auditorRows.map { row in
            CrossCheckFacts.TypeEdge(
                target: CrossCheckSamples.key(ledger),
                source: CrossCheckSamples.key(auditor),
                container: nil,
                mask: row.added.union([.edge, .sameTarget, .ownerTarget]),
                file: row.place.file,
                line: row.place.line,
                column: row.place.column
            )
        }
        facts.typeEdges += [TypeEdgeMask.member, .implicit].map { added in
            CrossCheckSamples.containerRow("Core.free()", ledger, mask: [.sameTarget, .ownerTarget, added])
        }
        facts.syntaxEdges = zip(locals, localEvidence).map { source, evidence in
            CrossCheckFacts.SyntaxEdge(
                source: source,
                target: ledger,
                kinds: [evidence.kind],
                targetClass: "concrete",
                aliasOnly: evidence.aliasOnly,
                references: evidence.references,
                conditionalReferences: 0,
                file: "Free.swift",
                line: evidence.line
            )
        }
        facts.syntaxEdges.append(CrossCheckSamples.edge(helper, stub))
        return facts
    }

    /// Facts with a pair on each side, no two of a pair's numbers equal. No
    /// draw has a syntax pair with an exported import, of two files or under
    /// two conditions.
    static func pairFacts() -> CrossCheckFacts {
        let imports = ["One.swift:1", "One.swift:2", "One.swift:3", "Two.swift:1", "Two.swift:2"]
        let conditions = ["DEBUG", "os(macOS)"]
        var facts = CrossCheckSamples.facts()
        facts.syntaxPairs = [
            SyntaxModuleEdge(
                fromModule: "Core",
                toModule: "Glibc",
                facts: imports.count,
                conditionalFacts: imports.count - 1,
                exportedFacts: conditions.count + 1,
                conditions: conditions,
                files: conditions.count
            )
        ]
        facts.moduleEdges = [
            IndexModuleEdge(
                fromModule: "Core",
                toModule: "Ext",
                kind: .package,
                references: imports.count,
                files: conditions.count
            )
        ]
        return facts
    }

    /// `edge` as if its first place were its last row's.
    private static func movedToLastRow(_ edge: CrossCheckIndexEdge, in facts: CrossCheckFacts) -> CrossCheckIndexEdge {
        let last = facts.typeEdges.last { $0.mask.contains(.edge) }
        return CrossCheckIndexEdge(
            source: edge.source,
            target: edge.target,
            rows: edge.rows,
            mask: edge.mask,
            file: last?.file,
            line: last?.line,
            column: last?.column
        )
    }

    /// Invariant: every field of every item, but its kind and a module
    /// value's `explainedBy`, is what §6.6 says for its family and side: a
    /// pair's and a value's own numbers; an edge's and a referrer's merged
    /// evidence and first place; a cycle's members, and the other side's
    /// cycles in its overlap group; a test target's edge count; and each
    /// endpoint's parts, `localTo` and `sharedBy`.
    /// Why it holds: `CrossCheck` merges the facts under each key before it
    /// lists an item, and takes the first place by file, line and column.
    /// Why it might not: a field read from the first or the last of several
    /// facts looks right on an item made of one; a place may be taken in the
    /// list's order, from a row that has none, or by line before file; the
    /// class of a merged edge may be taken from the edge whose place it
    /// shows, or from the last; an
    /// edge between two test types has two ends in one target; and an
    /// overlap group must be followed past its direct neighbours.
    /// Oracle: reference (`CrossCheckFieldsModel`, from the words of §6.2 and
    /// §6.6); shares the adapter of the facts and the order `NFC.precedes`,
    /// not the product's merges; planted defect: `lastPlaceDetected`.
    /// Tier: Strict (stop-ship).
    @Test("every field of the cross-check's items is what the facts give", .timeLimit(PBTBudget.timeLimit))
    func itemFieldsFollowTheFacts() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.fieldRuns), input: CrossCheckFactsGen.drawn) { drawn in
            PBTTrace.note(drawn)
            for label in CrossCheckFactsGen.labels(of: drawn) {
                tally.fire(label)
            }
            let failures = Self.fieldFailures(drawn.reference, CrossCheck.make(drawn.facts))
            if Self.checkEmpty(failures) == false {
                PBTTrace.firstFailure(drawn, latch: latch, clauses: failures)
            }
        }
        tally.report()
        tally.requireFired(Self.fieldAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("the items of the Coupling fixture's T1 facts have the fields model's fields")
    func fixtureFields() async throws {
        let facts = try await CrossCheckPBT.fixtureFacts()

        #expect(Self.checkEmpty(Self.fieldFailures(CrossCheckFactsGen.reference(facts), CrossCheck.make(facts))))
    }

    @Test("hand-built merged rows and edges, pairs, nested cycles and an import set give items with the model's fields")
    func handBuiltFields() {
        let samples = [
            Self.mergedFacts(),
            Self.pairFacts(),
            CrossCheckTests.nestedCycleFacts(CrossCheckSamples.plainMention),
            CrossCheckTests.importFacts(ceAll: 3)
        ]
        for facts in samples {
            #expect(Self.checkEmpty(Self.fieldFailures(CrossCheckFactsGen.reference(facts), CrossCheck.make(facts))))
        }
    }

    @Test("four rows are one edge at the first of their places, and two edges under one key one with both's evidence")
    func mergedEvidence() {
        let details = CrossCheck.make(Self.mergedFacts()).items.map(\.detail)
        var merged: [String] = []
        for case .indexEdge(let edge) in details {
            merged.append("\(edge.rows) rows, \(edge.file ?? "-"):\(edge.line ?? 0):\(edge.column ?? 0)")
        }
        for case .syntaxEdge(let edge) in details where edge.source.sharedBy == 2 {
            let alias = edge.aliasOnly ? "alias only" : "spelled"
            merged.append("\(edge.kinds), \(alias), \(edge.references) at \(edge.line ?? 0)")
        }

        #expect(merged == ["4 rows, Audit.swift:5:2", #"["signature", "stored_property"], spelled, 3 at 1"#])
    }

    @Test("a planted defect's block fails the fields comparison: an edge's first place moved to its last row's")
    func lastPlaceDetected() {
        let facts = Self.mergedFacts()
        let reference = CrossCheckFactsGen.reference(facts)
        let block = CrossCheck.make(facts)
        let moved = CrossCheckPBT.replacing(block, items: block.items.map { item in
            guard case .indexEdge(let edge) = item.detail else {
                return item
            }
            return CrossCheckItem(kind: item.kind, detail: .indexEdge(Self.movedToLastRow(edge, in: facts)))
        })
        let failures = Self.fieldFailures(reference, moved)

        #expect(Self.checkEmpty(Self.fieldFailures(reference, block)))
        #expect(failures.count == 2 && moved.countsBySide == block.countsBySide)
        PlantedDefect.expectDetected("an edge at its last row's place", sourceLocation: #_sourceLocation) {
            Self.checkEmpty(failures)
        }
    }
}
