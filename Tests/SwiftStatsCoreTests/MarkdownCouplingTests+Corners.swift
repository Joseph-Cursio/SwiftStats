//
//  MarkdownCouplingTests+Corners.swift
//  SwiftStatsCoreTests
//
//  The coupling Markdown's corner cases (M7b, design §8.5, step 8b's
//  review): tied types read in identity order in the three type lists
//  whatever order the block holds them in; a block whose only cycle is a
//  test target's says there is no cycle among production types and how
//  many were left out, not that the syntax graph has none; the examples,
//  three for every kind M7b produces, aren't cut at `MarkdownList.limit`;
//  and a module value reads as a whole count, an instability to two
//  places as the Modules table prints it, and in full when two places
//  would print two different instabilities alike.
//

@testable import SwiftStatsCore
import Testing

/// The coupling Markdown's corner cases.
extension MarkdownCouplingTests {
    /// A module value item of `module`'s `value` with `syntax` and `index`.
    private static func moduleValue(
        _ module: String,
        _ value: String,
        syntax: Double?,
        index: Double?
    ) -> CrossCheckItem {
        CrossCheckItem(
            kind: .unclassified,
            detail: .moduleValue(.init(module: module, value: value, syntax: syntax, index: index, explainedBy: []))
        )
    }

    @Test("tied types read in identity order in the most coupled, heaviest and LCOM4 lists, whatever their order")
    func ties() async throws {
        let tied = Self.values(ce: 3, wmc: 4, lcom4: 2)
        let types = [Self.type("Pong", tied), Self.type("Ping", tied)]
        let syntax = SyntaxTypeSamples.report(types, edges: [], unresolved: [])
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let lines = MarkdownCoupling.render(Self.scan(outcome.report, syntax))

            #expect(Self.typeRows(lines, from: "Most coupled types:", until: "Heaviest") == [
                "| `CouplingCore::Ping` | 3 | 3 / 0 / 0 / 0 | 5 |",
                "| `CouplingCore::Pong` | 3 | 3 / 0 / 0 / 0 | 5 |"
            ])
            #expect(Self.typeRows(lines, from: "Heaviest types:", until: "Types with") == [
                "| `CouplingCore::Ping` | 4 | 7 | 6 |", "| `CouplingCore::Pong` | 4 | 7 | 6 |"
            ])
            #expect(Self.typeRows(lines, from: "Types with LCOM4 > 1:", until: "LCOM4 not") == [
                "| `CouplingCore::Ping` | 2 | 6 | 2 |", "| `CouplingCore::Pong` | 2 | 6 | 2 |"
            ])
        }
    }

    @Test("a block whose only cycle is a test target's says none is among production types, and how many were left out")
    func testCyclesOnly() async throws {
        var helper = Self.values(ce: 1, wmc: 1, lcom4: 1)
        helper.isTest = true
        let test = SyntaxTypeSamples.type(SyntaxTypeSamples.identity("CouplingCoreTests", "Helper"), helper)
        let lone = Self.type("Lone", Self.values(ce: 0, wmc: 0, lcom4: 1))
        let syntax = SyntaxCouplingReport(
            types: [lone, test],
            typeEdges: [SyntaxTypeSamples.edge(test.identity, test.identity)],
            typeCycles: [SyntaxCouplingReport.TypeCycle(number: 1, members: [test.identity])],
            moduleEdges: [],
            unresolvedExtensions: [],
            crossCheck: Self.compared([])
        )
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let lines = MarkdownCoupling.render(Self.scan(outcome.report, syntax))

            #expect(IndexReportHarness.part(lines, from: "Type cycles (syntax):", to: "Most coupled") == [
                "Type cycles (syntax):", "", MarkdownCoupling.noProductionCycles, "",
                "(cycles left out, not wholly of production types: 1 of 1; the JSON lists all)", ""
            ])
            #expect(lines.contains(MarkdownCoupling.noCycles) == false)
            #expect(MarkdownCoupling.noProductionCycles == "No type cycles among production types.")
        }
    }

    @Test("every kind M7b produces shows three examples, and the examples aren't cut at 50 rows")
    func examplesUncut() async throws {
        let kinds = CrossCheckKind.produced.filter { $0 != .unclassified }
        let items = kinds.flatMap { kind in
            (1...4).map { number in
                CrossCheckItem(
                    kind: kind,
                    detail: .testModule(.init(module: "\(kind.rawValue)\(number)", syntaxEdges: number))
                )
            }
        }
        let syntax = SyntaxTypeSamples.report([], edges: [], unresolved: []).with(crossCheck: Self.compared(items))
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let crossCheck = MarkdownIndex.crossCheck(Self.scan(outcome.report, syntax))
            let examples = IndexReportHarness.part(crossCheck, from: "Examples:", to: "Unclassified")
            let rows = examples.filter { $0.hasPrefix("| ") }.dropFirst(2)

            #expect(kinds.count == 20)
            #expect(rows.count == 3 * kinds.count)
            #expect(rows.count > MarkdownList.limit)
            for kind in kinds {
                #expect(rows.filter { $0.hasPrefix("| \(kind.rawValue) |") } == (1...3).map { number in
                    "| \(kind.rawValue) | testModules | syntax | `\(kind.rawValue)\(number)`: \(number) syntax edges |"
                }, "\(kind)")
            }
            #expect(examples.contains { $0.hasPrefix("(first") } == false)
        }
    }

    @Test("""
        a module value reads as a whole count, an instability to two places as the Modules table prints it, and \
        in full when two places would print two different instabilities alike
        """)
    func moduleValues() async throws {
        let items = [
            Self.moduleValue("A", "cePackage", syntax: 2, index: 3),
            Self.moduleValue("B", CrossCheck.ratioValue, syntax: 0.6, index: 1),
            Self.moduleValue("C", CrossCheck.ratioValue, syntax: 1.0 / 6.0, index: 4.0 / 23.0),
            Self.moduleValue("D", CrossCheck.ratioValue, syntax: 0, index: nil)
        ]
        let syntax = SyntaxTypeSamples.report([], edges: [], unresolved: []).with(crossCheck: Self.compared(items))
        try await CouplingFixtureScan.syntaxOnly().run { _, outcome in
            let crossCheck = MarkdownIndex.crossCheck(Self.scan(outcome.report, syntax))
            let rows = IndexReportHarness.part(crossCheck, from: "Unclassified:", to: "Values with")
                .filter { $0.hasPrefix("| moduleValues |") }

            #expect(rows == [
                "| moduleValues | — | `A` cePackage: syntax 2, index 3 |",
                "| moduleValues | — | `B` instability: syntax 0.60, index 1.00 |",
                "| moduleValues | — | `C` instability: syntax 0.16666666666666666, index 0.17391304347826086 |",
                "| moduleValues | — | `D` instability: syntax 0.00, index — |"
            ])
            #expect(crossCheck.contains("| unclassified | — | — | no rule explains it | moduleValues | 4 |"))
        }
    }
}
