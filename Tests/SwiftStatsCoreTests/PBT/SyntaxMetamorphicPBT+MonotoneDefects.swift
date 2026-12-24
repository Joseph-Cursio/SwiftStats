//
//  SyntaxMetamorphicPBT+MonotoneDefects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to R2.9's shared check
//  (`checkGrowth`; design D15, design-v2 §9). Its card's three, an edge's
//  kinds replaced by its last reference's, not united, cycles computed
//  without the newest edge, and an import counted per file rather than per
//  pair, are each applied to both measures of an addition and give the
//  planted product's output there (checked against it in scratch); the
//  import's addition is a named example's, the other two's are built here,
//  since no example adds an edge's last reference or a target's last edge.
//  For the clauses those leave alone, blocks changed by hand: one that
//  keeps the cycles of before the addition, drops a type, an edge or
//  another target's pair, lowers a count, parts an old cycle, numbers a
//  type by another cycle, misses a bump, or moves a module value the edit
//  doesn't name. The check must fail on each.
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
            conditionalReferences: edge.conditionalReferences,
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

    /// `A0` storing an `A1` in `Alpha`, and the addition of a method's
    /// parameter: of `A0` naming `A1`, beside that edge, or, when `closes`,
    /// of `A1` naming `A0`, closing a cycle. Either way the added reference
    /// is the last in the target's one file.
    static func lastReferenceEdit(closes: Bool) -> SyntaxModuleEdit {
        let draft = SyntaxModuleEditGenTests.handBuilt(parents: [0: 0, 1: 1], references: [(0, 1)])
        let draw = SyntaxModuleEditGenTests.growthDraw(
            imports: false,
            closes: closes,
            beside: closes == false,
            form: .signature
        )
        return SyntaxModuleEditGen.grow(draft, draw)
    }

    /// `built` with the signature alone as the kind of each edge having
    /// it: on `lastReferenceEdit(closes: false)`'s measures (and only shown
    /// there), the output of a product whose edge keeps its last
    /// reference's kind, the added signature's.
    static func keepingLastKind(_ built: SyntaxCouplingBuilder.Built) -> SyntaxCouplingBuilder.Built {
        let edges = built.report.typeEdges.map { listed in
            listed.kinds.contains(.signature) ? edge(listed, kinds: [.signature]) : listed
        }
        return rebuilt(built, types: built.report.types, edges: edges, cycles: built.report.typeCycles)
    }

    /// `built`, a block of one target, with the cycles of its edges but
    /// the one first spelled last, by file, then line, then its place in
    /// the list: the output of a product computing cycles without the
    /// newest edge.
    static func withoutNewestEdge(_ built: SyntaxCouplingBuilder.Built) -> SyntaxCouplingBuilder.Built {
        let edges = built.report.typeEdges
        let newest = edges.indices.max { lhs, rhs in
            (edges[lhs].file ?? "", edges[lhs].line ?? 0, lhs) < (edges[rhs].file ?? "", edges[rhs].line ?? 0, rhs)
        }
        let cycles = ReachabilityModel.components(
            nodes: built.report.types.map(\.identity),
            edges: edges.indices.filter { $0 != newest }.map { (edges[$0].source, edges[$0].target) }
        )
        return cycled(built, by: cycles.map(Array.init), order: identityPrecedes)
    }

    /// `built` with each import pair listed once for each of its files,
    /// and each target's `importPairs` counting those rows: the output of a
    /// product that counts imports per file, not per pair, on a package
    /// where each file imports a module once, no import under an `#if` or
    /// `@_exported` (each row keeps the whole pair's `conditionalFacts`,
    /// `conditions` and `exportedFacts`).
    static func pairsPerFile(_ built: SyntaxCouplingBuilder.Built) -> SyntaxCouplingBuilder.Built {
        let rows = built.report.moduleEdges.flatMap { edge in
            Array(repeating: pair(edge, facts: 1, files: 1), count: edge.files)
        }
        let values = built.moduleValues.map { name, values in
            let importPairs = rows.count { $0.fromModule == name }
            return (name, moduleValues(values, cePackage: values.cePackage, importPairs: importPairs))
        }
        return SyntaxCouplingBuilder.Built(
            report: listing(rows, in: built).report,
            moduleValues: Dictionary(uniqueKeysWithValues: values),
            warnings: built.warnings
        )
    }

    @Test("a planted defect's block fails addingAReferenceOnlyGrows' law: an edge's kinds replaced, not united")
    func replacedKindsDefectDetected() {
        let edit = Self.lastReferenceEdit(closes: false)
        guard let (original, grown) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let (plantedOriginal, planted) = (Self.keepingLastKind(original), Self.keepingLastKind(grown))

        #expect(edit.labels.contains(SyntaxModuleEditGen.besideEdge))
        #expect(Self.edges(original) == [#"A0>A1 ["stored_property"]:1"#])
        #expect(Self.edges(grown) == [#"A0>A1 ["signature", "stored_property"]:2"#])
        #expect(Self.checkGrowth(grown, original: original, edit: edit))
        #expect(Self.edges(planted) == [#"A0>A1 ["signature"]:2"#])
        PlantedDefect.expectDetected("an edge's kinds replaced, not united", sourceLocation: #_sourceLocation) {
            Self.checkGrowth(planted, original: plantedOriginal, edit: edit)
        }
    }

    @Test("a planted defect's block fails addingAReferenceOnlyGrows' law: cycles computed without the newest edge")
    func newestEdgeDefectDetected() {
        let edit = Self.lastReferenceEdit(closes: true)
        guard let (original, grown) = Self.additionMeasures(edit) else {
            Issue.record("the drafted package couldn't be written")
            return
        }
        let (plantedOriginal, planted) = (Self.withoutNewestEdge(original), Self.withoutNewestEdge(grown))

        #expect(edit.labels.contains(SyntaxModuleEditGen.closesCycle))
        #expect(Self.cycles(grown) == ["1: A0 A1"])
        #expect(Self.checkGrowth(grown, original: original, edit: edit))
        #expect(Self.cycles(planted).isEmpty)
        #expect(Self.cycleNumbers(planted) == ["A0 0", "A1 0"])
        PlantedDefect.expectDetected("cycles computed without the newest edge", sourceLocation: #_sourceLocation) {
            Self.checkGrowth(planted, original: plantedOriginal, edit: edit)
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
            "the cycles of before the addition kept": Self.cycled(
                grown,
                by: original.report.typeCycles.map(\.members),
                order: Self.identityPrecedes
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
        let (plantedOriginal, planted) = (Self.pairsPerFile(original), Self.pairsPerFile(grown))

        #expect(Self.checkGrowth(grown, original: original, edit: edit))
        #expect(Self.pairs(planted) == Array(repeating: "Alpha>Beta 1 in 1", count: 3))
        #expect(Self.moduleCounts("Alpha", in: planted) == "ce 1 pairs 3 ca 0 tests 0 instability 1.0")
        PlantedDefect.expectDetected("an import counted per file", sourceLocation: #_sourceLocation) {
            Self.checkGrowth(planted, original: plantedOriginal, edit: edit)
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
