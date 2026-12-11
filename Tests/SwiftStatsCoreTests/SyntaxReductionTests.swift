//
//  SyntaxReductionTests.swift
//  SwiftStatsCoreTests
//
//  The per-target reduction of a scan's walk (M7b, design §1.3 item 4):
//  the walk hands each target's whole analysis over in walk order and
//  keeps only what the package pass reads, and the parts the reduction
//  merges are what one join over every target gives, records in their
//  order and warnings in the join's order, a record of no walked target
//  and one in no walked file of a target included, and the block the
//  builder gives.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// The per-target reduction of a scan's walk.
@Suite("Syntax reduction")
struct SyntaxReductionTests {
    @Test("a scan's walk hands each target over whole, in walk order, and keeps what the package pass reads")
    func walkHandsOver() throws {
        let inputs = try SyntaxWalkHarness.coupling()
        let whole = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        var handed: [ModuleSyntax] = []
        let reduced = SyntaxWalk.run(
            Array(zip(inputs.targets, inputs.parsedByTarget)),
            names: inputs.names,
            options: SyntaxWalk.options(ignoresCaseStatements: false),
            table: PlatformTableLocator.locate(SyntaxWalkHarness.fixtureTable).table
        ) { handed.append($0) }

        #expect(handed.map(\.module) == whole.modules.map(\.module))
        #expect(handed.map(\.analysis) == whole.modules.map(\.analysis))
        #expect(whole.modules.contains { $0.analysis.types.isEmpty == false })
        #expect(reduced.modules.map(\.module) == whole.modules.map(\.module))
        #expect(reduced.modules.map(\.files) == whole.modules.map(\.files))
        #expect(reduced.modules.map(\.analysis.imports) == whole.modules.map(\.analysis.imports))
        #expect(reduced.modules.allSatisfy { module in
            let analysis = module.analysis
            return analysis.functions.isEmpty && analysis.types.isEmpty && analysis.typeEdges.isEmpty
                && analysis.typeCycles.isEmpty && analysis.unresolvedExtensions.isEmpty
        })
        #expect(reduced.package == whole.package)
        #expect(reduced.warnings == whole.warnings)
    }

    @Test("the merged parts equal one join over every target, records of no walked target or file included")
    func mergedEqualsOneJoin() throws {
        let alpha = "func one() -> Int {\n    1\n}\n\nfunc two() {}\n\n"
            + "struct Box {}\n\nstruct Crate {\n    let box: Box\n}\n"
        let harness = try SyntaxCouplingHarness.targets([
            "Alpha": [(name: "A.swift", source: alpha)],
            "Beta": [(name: "B.swift", source: "func three() {}\n\nfunc four() {}\n")]
        ])
        let ghost = try SyntaxCouplingHarness.targets(["Ghost": [(name: "G.swift", source: "func ghost() {}\n")]])
            .measured.records
        let stray = try SyntaxCouplingHarness.targets(["Alpha": [(name: "Z.swift", source: "func stray() {}\n")]])
            .measured.records
        let kept = harness.measured.records.filter { record in
            record.key.hasSuffix("two()") == false && record.key.hasSuffix("three()") == false
        }
        let records = Array(kept.prefix(1)) + ghost + Array(kept.dropFirst()) + stray
        let parsed = zip(harness.inputs.targets, harness.inputs.parsedByTarget).flatMap { target, files in
            files.map { (module: target.name, file: $0) }
        }
        let syntax = harness.syntax
        let one = SyntaxRecordJoin.join(records, syntax: syntax, files: parsed)
        let names = harness.inputs.names
        var reduction = SyntaxReduction(records, collected: harness.collected, parsed: parsed, names: names)
        for module in syntax.modules {
            reduction.reduce(module)
        }
        let (joined, coupling) = reduction.finish(syntax)

        #expect(joined.records == one.records)
        #expect(joined.matches == one.matches)
        #expect(joined.warnings == one.warnings)
        #expect(joined.warnings.map(\.message) == [
            "no complexity score for Ghost::func ghost()",
            "no complexity score for Alpha::func stray()",
            "complexity of two() at line 5 (inside a macro's arguments?) joins no record",
            "complexity of three() at line 1 (inside a macro's arguments?) joins no record"
        ])
        #expect(joined.records.map(\.key) == records.map(\.key))
        #expect(joined.records.map(\.key) == [
            "Alpha::func one() -> Int", "Ghost::func ghost()", "Beta::func four()", "Alpha::func stray()"
        ])
        #expect(joined.matches.map { $0?.module } == [0, nil, 1, nil])
        let built = harness.built()
        #expect(coupling.report.typeEdges.map(\.source.typePath) == ["Crate"])
        #expect(coupling.report == built.report)
        #expect(coupling.warnings == built.warnings)
        #expect(coupling.moduleValues == built.moduleValues)
    }
}
