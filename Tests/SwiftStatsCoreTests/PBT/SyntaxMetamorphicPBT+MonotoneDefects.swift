//
//  SyntaxMetamorphicPBT+MonotoneDefects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to R2.9's shared check
//  (`checkGrowth`; design D15, design-v2 §9): the card's three, an edge's
//  kinds replaced by the added reference's, not united; cycles computed
//  without the newest edge; and an import counted per file rather than per
//  pair; and, for the clauses those leave alone, a block that drops a type,
//  an edge or another target's pair, lowers a count, parts an old cycle,
//  numbers a type by another cycle, misses a bump, or moves a module value
//  the edit doesn't name. Each defect is a change to a named example's
//  measures giving the planted product's output, and the check must fail on
//  it.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxMetamorphicPBT {
    /// `built` listing the import pairs `pairs`.
    static func listing(
        _ pairs: [SyntaxModuleEdge],
        in built: SyntaxCouplingBuilder.Built
    ) -> SyntaxCouplingBuilder.Built {
        let report = built.report
        return SyntaxCouplingBuilder.Built(
            report: SyntaxCouplingReport(
                types: report.types,
                typeEdges: report.typeEdges,
                typeCycles: report.typeCycles,
                moduleEdges: pairs,
                unresolvedExtensions: report.unresolvedExtensions,
                crossCheck: report.crossCheck
            ),
            moduleValues: built.moduleValues,
            warnings: built.warnings
        )
    }

    /// The block JSON `object` with the number `key` of each type whose
    /// path is `path` set to `value`.
    static func numberSet(_ object: Any, _ key: String, ofTypesAt path: String, to value: Int) -> Any {
        guard var block = object as? [String: Any], let types = block["types"] as? [[String: Any]] else {
            return object
        }
        block["types"] = types.map { type in
            var changed = type
            changed[key] = type["typePath"] as? String == path ? value : type[key]
            return changed
        }
        return block
    }

    /// `edge` with `kinds` in place of its own.
    static func edge(_ edge: SyntaxTypeEdge, kinds: [SyntaxTypeEdge.Kind]) -> SyntaxTypeEdge {
        SyntaxTypeEdge(
            source: edge.source,
            target: edge.target,
            kinds: kinds,
            targetClass: edge.targetClass,
            weakOrUnowned: edge.weakOrUnowned,
            references: edge.references,
            aliasOnly: edge.aliasOnly,
            file: edge.file,
            line: edge.line
        )
    }

    /// `pair` with `facts` facts in `files` files.
    static func pair(_ pair: SyntaxModuleEdge, facts: Int, files: Int) -> SyntaxModuleEdge {
        SyntaxModuleEdge(
            fromModule: pair.fromModule,
            toModule: pair.toModule,
            facts: facts,
            conditionalFacts: pair.conditionalFacts,
            exportedFacts: pair.exportedFacts,
            conditions: pair.conditions,
            files: files
        )
    }

    /// `built` with each import pair listed once for each of its files: the
    /// output of a product that counts imports per file, not per pair, on
    /// a package where each file imports a module once.
    static func pairsPerFile(_ built: SyntaxCouplingBuilder.Built) -> SyntaxCouplingBuilder.Built {
        let rows = built.report.moduleEdges.flatMap { edge in
            Array(repeating: pair(edge, facts: 1, files: 1), count: edge.files)
        }
        return listing(rows, in: built)
    }

    @Test("a planted defect's block fails addingAReferenceOnlyGrows' law: an edge's kinds replaced, not united")
    func replacedKindsDefectDetected() {
        let draft = SyntaxModuleEditGenTests.handBuilt(parents: [0: 0, 1: 1], references: [(0, 1)])
        let draw = SyntaxModuleEditGenTests.growthDraw(imports: false, closes: false, beside: true, form: .signature)
        let edit = SyntaxModuleEditGen.grow(draft, draw)
        guard let (original, grown) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let (types, edges) = (grown.report.types, grown.report.typeEdges)
        let planted = Self.rebuilt(
            grown,
            types: types,
            edges: edges.map { Self.edge($0, kinds: [.signature]) },
            cycles: []
        )

        #expect(edit.labels.contains(SyntaxModuleEditGen.besideEdge))
        #expect(Self.edges(original) == [#"A0>A1 ["stored_property"]:1"#])
        #expect(Self.edges(grown) == [#"A0>A1 ["signature", "stored_property"]:2"#])
        #expect(Self.checkGrowth(grown, original: original, edit: edit))
        PlantedDefect.expectDetected("an edge's kinds replaced, not united", sourceLocation: #_sourceLocation) {
            Self.checkGrowth(planted, original: original, edit: edit)
        }
    }

    @Test("a planted defect's block fails addingAReferenceOnlyGrows' law: cycles, types, edges or counts that shrink")
    func shrunkGraphDefectsDetected() {
        let edit = Self.joiningEdit()
        guard let (original, grown) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let (types, edges, cycles) = (grown.report.types, grown.report.typeEdges, grown.report.typeCycles)
        let parted = SyntaxCouplingReport.TypeCycle(number: 1, members: Array(types.dropLast().map(\.identity)))
        let planted = [
            "cycles computed without the newest edge": Self.rebuilt(
                grown,
                types: original.report.types,
                edges: edges,
                cycles: original.report.typeCycles
            ),
            "an old cycle parted": Self.rebuilt(grown, types: types, edges: edges, cycles: [parted]),
            "an old edge lost": Self.rebuilt(grown, types: types, edges: Array(edges.dropFirst()), cycles: cycles),
            "an old type lost": Self.rebuilt(grown, types: types.dropLast(), edges: edges, cycles: cycles)
        ]
        // `A3` has a `ceTotal`, a `caWithinModule` and a `cycle` of 1.
        let numbers = [("ceTotal", 0), ("caWithinModule", 0), ("cycle", cycles.count + 1)]

        #expect(Self.checkGrowth(grown, original: original, edit: edit))
        for (defect, built) in planted.sorted(by: { $0.key < $1.key }) {
            PlantedDefect.expectDetected(defect, sourceLocation: #_sourceLocation) {
                Self.checkGrowth(built, original: original, edit: edit)
            }
        }
        for (key, value) in numbers {
            let changed = Self.adjusted(grown) { Self.numberSet($0, key, ofTypesAt: "A3", to: value) }
            guard let changed else {
                Issue.record("the block couldn't be read back")
                continue
            }
            PlantedDefect.expectDetected("\(key) of A3 is \(value)", sourceLocation: #_sourceLocation) {
                Self.checkGrowth(changed, original: original, edit: edit)
            }
        }
    }

    @Test("a planted defect's block fails addingAReferenceOnlyGrows' law: an import per file, or a pair not bumped")
    func importPairDefectsDetected() {
        let edit = Self.bumpingEdit()
        guard let (original, grown) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let other = SyntaxModuleEdge(
            fromModule: "Beta",
            toModule: "Foundation",
            facts: 1,
            conditionalFacts: 0,
            exportedFacts: 0,
            conditions: [],
            files: 1
        )
        let listed = Self.listing(original.report.moduleEdges + [other], in: original)

        #expect(Self.checkGrowth(grown, original: original, edit: edit))
        #expect(Self.pairs(Self.pairsPerFile(grown)) == Array(repeating: "Alpha>Beta 1 in 1", count: 3))
        PlantedDefect.expectDetected("an import counted per file", sourceLocation: #_sourceLocation) {
            Self.checkGrowth(Self.pairsPerFile(grown), original: Self.pairsPerFile(original), edit: edit)
        }
        PlantedDefect.expectDetected("the added import not counted", sourceLocation: #_sourceLocation) {
            Self.checkGrowth(
                Self.listing(original.report.moduleEdges, in: grown),
                original: original,
                edit: edit
            )
        }
        PlantedDefect.expectDetected("another target's pair lost", sourceLocation: #_sourceLocation) {
            Self.checkGrowth(grown, original: listed, edit: edit)
        }
    }

    @Test("a planted defect's block fails addingAReferenceOnlyGrows' law: a module value moved or left")
    func moduleValueDefectsDetected() {
        let edit = Self.crossTargetEdit()
        guard let (original, grown) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let values = grown.moduleValues
        let planted = [
            "the two targets' values exchanged": ["Alpha": values["Beta"], "Beta": values["Alpha"]],
            "the imported target's ca left": ["Alpha": values["Alpha"], "Beta": original.moduleValues["Beta"]],
            "the importing target's ce left": ["Alpha": original.moduleValues["Alpha"], "Beta": values["Beta"]],
            "a target's values lost": ["Alpha": values["Alpha"]]
        ]

        #expect(Self.checkGrowth(grown, original: original, edit: edit))
        for (defect, changed) in planted.sorted(by: { $0.key < $1.key }) {
            PlantedDefect.expectDetected(defect, sourceLocation: #_sourceLocation) {
                let built = SyntaxCouplingBuilder.Built(
                    report: grown.report,
                    moduleValues: changed.compactMapValues(\.self),
                    warnings: grown.warnings
                )
                return Self.checkGrowth(built, original: original, edit: edit)
            }
        }
    }
}
