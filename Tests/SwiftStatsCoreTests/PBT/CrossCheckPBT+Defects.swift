//
//  CrossCheckPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to the checks that the
//  cross-check's two random properties make (M7b, design D15, §6.2, §6.3,
//  §6.7). To `classificationMatchesReference`'s: rules 7 and 11 read in each
//  other's place; a mask of several reference classes read as its first; a
//  local type's owner taken from another target (rule 13's fourth step);
//  and items left in the order their facts were drawn, which only the
//  shuffle shows. To `itemsAreTheSymmetricDifference`'s: a module value
//  counted from edges that aren't its own. Each defect is a function of
//  the block of hand-built facts, giving the planted product's output on
//  those facts (checked against it in scratch), and no general copy of that
//  product. Each check must pass on the block and fail on the defect's.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckPBT {
    /// `block` with `items` replacing its own.
    static func replacing(_ block: CrossCheckReport, items: [CrossCheckItem]) -> CrossCheckReport {
        CrossCheckReport(
            notCompared: block.notCompared,
            agreements: block.agreements,
            excluded: block.excluded,
            items: items
        )
    }

    /// `block` with its items of kind `kind` given `planted`, in their
    /// places.
    static func relabelling(
        _ block: CrossCheckReport,
        _ kind: CrossCheckKind,
        as planted: CrossCheckKind
    ) -> CrossCheckReport {
        replacing(block, items: block.items.map { item in
            item.kind == kind ? CrossCheckItem(kind: planted, detail: item.detail) : item
        })
    }

    /// Facts whose one edge, only in the index, crosses modules and comes
    /// from another target's extension alone: rules 7 and 11 both apply, to
    /// it and to its referrer.
    static func foreignCrossingFacts() -> CrossCheckFacts {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let auditor = CrossCheckSamples.nominal("Ext", "Auditor")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addBoth(auditor)
        facts.typeEdges = [
            CrossCheckSamples.row(
                ledger,
                auditor,
                mask: [.edge, .sameTarget, .foreignTarget, .typeMention, .siteForeignPlain]
            )
        ]
        return facts
    }

    /// Facts with three edges from `Core`'s types to `Ledger`, only in the
    /// index and of one kind, the first by key drawn last, and no referrer.
    static func unsortedEdgeFacts() -> CrossCheckFacts {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let sources = ["Gamma", "Beta", "Alpha"].map { CrossCheckSamples.nominal("Core", $0) }
        var facts = CrossCheckSamples.facts()
        for type in [ledger] + sources {
            facts.addBoth(type)
        }
        facts.typeEdges = sources.map { source in
            CrossCheckSamples.row(source, ledger, mask: [.edge, .otherTarget, .ownerTarget, .typeMention, .sitePlain])
        }
        return facts
    }

    /// The block of `facts`, as `unsortedEdgeFacts()` or a shuffle of them,
    /// with its items, edges of one kind and side, in their rows' order.
    static func keepingDrawnOrder(_ facts: CrossCheckFacts) -> CrossCheckReport {
        let block = CrossCheck.make(facts)
        let drawn = facts.typeEdges.compactMap { row in
            block.items.first { item in
                guard case .indexEdge(let edge) = item.detail else {
                    return false
                }
                return edge.source.typePath == row.source?.typePath
            }
        }
        return replacing(block, items: drawn)
    }

    /// Expects the reference comparison on `facts` to pass on their block
    /// and to detect `planted`, the output of `defect`.
    private static func expectDetected(
        _ defect: String,
        on facts: CrossCheckFacts,
        sourceLocation: SourceLocation = #_sourceLocation,
        planted: (CrossCheckReport) -> CrossCheckReport
    ) {
        let items = CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts))
        let block = CrossCheck.make(facts)
        let changed = planted(block)

        #expect(checkReference(items, block), sourceLocation: sourceLocation)
        #expect(changed.items.count == block.items.count && changed != block, sourceLocation: sourceLocation)
        PlantedDefect.expectDetected(defect, sourceLocation: sourceLocation) {
            checkReference(items, changed)
        }
    }

    @Test("a planted defect's block fails the reference comparison: rules 7 and 11 swapped")
    func swappedRulesDetected() {
        Self.expectDetected("rules 7 and 11 swapped", on: Self.foreignCrossingFacts()) { block in
            Self.relabelling(block, .crossModule, as: .extensionPlacement)
        }
    }

    @Test("a planted defect's block fails the reference comparison: a mask of two classes read as its first")
    func firstClassDetected() {
        let mask: TypeEdgeMask = [.edge, .sameTarget, .ownerTarget, .implicit, .typeMention, .sitePlain]

        Self.expectDetected("a mask read as its first class", on: CrossCheckTests.pairFacts(mask)) { block in
            Self.relabelling(block, .unclassified, as: .implicitOnly)
        }
    }

    @Test("a planted defect's block fails the reference comparison: a local type owned by another target's type")
    func foreignOwnerDetected() {
        let facts = CrossCheckTests.extensionFacts(
            in: CrossCheckTests.staticContext,
            named: "Remote",
            owner: CrossCheckSamples.nominal("Ext", "Remote")
        )

        Self.expectDetected("a local type's owner from another target", on: facts) { block in
            Self.relabelling(block, .unclassified, as: .localTypePlacement)
        }
    }

    @Test("a planted defect's block passes the reference comparison, not the shuffle: items in their rows' order")
    func drawnOrderDetected() {
        let facts = Self.unsortedEdgeFacts()
        let keys = Array(0..<CrossCheckFactsGen.shuffleKeys).reversed().map(\.self)
        let shuffled = CrossCheckFactsGen.shuffled(facts, keys: keys)
        let kept = Self.keepingDrawnOrder(facts)
        let moved = Self.keepingDrawnOrder(shuffled)

        #expect(Self.checkShuffle(CrossCheck.make(facts), CrossCheck.make(shuffled)))
        #expect(Self.checkReference(CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts)), kept))
        #expect(kept.items.count == facts.typeEdges.count)
        PlantedDefect.expectDetected("items in the order their rows are drawn", sourceLocation: #_sourceLocation) {
            Self.checkShuffle(kept, moved)
        }
    }

    @Test("a planted defect's block fails the set model: a test target counted among a module's production importers")
    func testImporterCounted() {
        let core = ["CoreTests", "Ext"].map { importer in
            IndexModuleEdge(fromModule: importer, toModule: "Core", kind: .package, references: 1, files: 1)
        }
        var facts = CrossCheckSamples.facts()
        facts.moduleEdges = core
        facts.syntaxPairs = core.map { CrossCheckSamples.pair($0.fromModule, $0.toModule, facts: 1, conditional: 0) }
        for importer in core.map(\.fromModule) {
            facts.moduleValues[importer] = CrossCheckSamples.values(ceAll: 1, cePackage: 1, caDirect: 0, caTests: 0)
        }
        facts.moduleValues["Core"] = CrossCheckSamples.values(ceAll: 0, cePackage: 0, caDirect: 1, caTests: 1)
        let reference = CrossCheckFactsGen.reference(facts)
        let block = CrossCheck.make(facts)
        let counted = CrossCheckItem(kind: .unclassified, detail: .moduleValue(.init(
            module: "Core",
            value: "caDirect",
            syntax: 1,
            index: Double(core.count),
            explainedBy: []
        )))

        #expect(Self.checkModel(reference, block))
        PlantedDefect.expectDetected("a test importer counted in caDirect", sourceLocation: #_sourceLocation) {
            Self.checkModel(reference, Self.replacing(block, items: block.items + [counted]))
        }
    }
}
