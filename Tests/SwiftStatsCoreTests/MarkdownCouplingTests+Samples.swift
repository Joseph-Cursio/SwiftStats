//
//  MarkdownCouplingTests+Samples.swift
//  SwiftStatsCoreTests
//
//  Hand-made coupling blocks for the coupling Markdown's tests (M7b,
//  design §8.5, §9.2), their numbers given by the tests: one mixing
//  production, test and extension-group types, cycles of both scopes,
//  the tests' import pairs and an unresolved extension in each scope;
//  and one with 55 of everything a list prints, type paths holding a
//  backtick, and a cross-check of five items of one kind, a five-member
//  cycle and 55 unclassified items.
//

@testable import SwiftStatsCore
import Testing

/// Hand-made coupling blocks for the Markdown.
extension MarkdownCouplingTests {
    /// The types of `populations`: production `Lone`, `Ping` and `Pong`,
    /// a test type `Helper` and an extension group `Array`.
    struct Population {
        /// A production type in no cycle.
        let lone: SyntaxTypeSamples.Values
        /// A production type in a cycle with `pong`.
        let ping: SyntaxTypeSamples.Values
        /// A production type in a cycle with `ping`.
        let pong: SyntaxTypeSamples.Values
        /// A test type in a cycle of its own.
        let test: SyntaxTypeSamples.Values
        /// An extension group.
        let group: SyntaxTypeSamples.Values
        /// The import pairs.
        let pairs: [SyntaxModuleEdge]
    }

    /// How many entries the cut lists are given.
    static let count = 55
    /// How many items of one kind the examples are given.
    static let sameKind = 5

    /// A production type of `CouplingCore` at `path` with `values`.
    static func type(_ path: String, _ values: SyntaxTypeSamples.Values) -> SyntaxTypeValues {
        SyntaxTypeSamples.type("CouplingCore", path, values)
    }

    /// The samples' values with `ceTotal`, `wmcCognitive` and `lcom4`
    /// replaced, `no_state_use` when `lcom4` is nil.
    static func values(ce ceTotal: Int, wmc: Int, lcom4: Int?) -> SyntaxTypeSamples.Values {
        var values = SyntaxTypeSamples.Values()
        values.ceTotal = ceTotal
        values.wmcCognitive = wmc
        values.lcom4 = lcom4
        values.nullReason = lcom4 == nil ? .noStateUse : nil
        return values
    }

    /// An import pair of `facts` imports, `conditional` of them under
    /// `#if os(Linux)`.
    static func pair(_ source: String, _ target: String, facts: Int, conditional: Int) -> SyntaxModuleEdge {
        SyntaxModuleEdge(
            fromModule: source,
            toModule: target,
            facts: facts,
            conditionalFacts: conditional,
            exportedFacts: 0,
            conditions: conditional > 0 ? ["os(Linux)"] : [],
            files: 1
        )
    }

    /// A compared cross-check holding `items`, each family agreeing once.
    static func compared(_ items: [CrossCheckItem]) -> CrossCheckReport {
        CrossCheckReport(
            notCompared: nil,
            agreements: CrossCheckFamily.agreeing.map { CrossCheckReport.Agreement(family: $0, count: 1) },
            excluded: CrossCheckReport.Excluded(selfPairs: 0, implicitModulePairs: 0),
            items: items
        )
    }

    /// `population`'s types, `Pong` before `Ping` so that only the
    /// identity tie-break puts `Ping` first; the edges `Ping ↔ Pong`, the group to `Lone`
    /// and the test type to itself; the cycles `Ping`, `Pong` and the test
    /// type's, numbered by their `cycle`; its import pairs; and an
    /// unresolved extension in each scope.
    static func populations(_ population: Population) -> SyntaxCouplingReport {
        let lone = type("Lone", population.lone)
        let ping = type("Ping", population.ping)
        let pong = type("Pong", population.pong)
        let test = SyntaxTypeSamples.type(SyntaxTypeSamples.identity("CouplingCoreTests", "Helper"), population.test)
        let group = SyntaxTypeSamples.type(SyntaxTypeSamples.group("CouplingCore", "Array"), population.group)
        return SyntaxCouplingReport(
            types: [lone, pong, ping, test, group],
            typeEdges: [
                SyntaxTypeSamples.edge(ping.identity, pong.identity),
                SyntaxTypeSamples.edge(pong.identity, ping.identity),
                SyntaxTypeSamples.edge(group.identity, lone.identity),
                SyntaxTypeSamples.edge(test.identity, test.identity)
            ],
            typeCycles: [
                SyntaxCouplingReport.TypeCycle(number: ping.cycle ?? 0, members: [ping.identity, pong.identity]),
                SyntaxCouplingReport.TypeCycle(number: test.cycle ?? 0, members: [test.identity])
            ],
            moduleEdges: population.pairs,
            unresolvedExtensions: [
                SyntaxUnresolvedExtension(module: "CouplingCore", extendedType: "Ledger.Gone", file: "A", line: 1),
                SyntaxUnresolvedExtension(module: "CouplingCoreTests", extendedType: "Gone", file: "B", line: 1)
            ],
            crossCheck: compared([])
        )
    }

    /// 55 production types ``Type`1`` to ``Type`55``, each with `values`
    /// and in a cycle of its own; 55 wholly conditional pairs; and a
    /// cross-check of five `crossModule` pairs, a five-member
    /// `nestingFamily` cycle and 55 unclassified test modules.
    static func many(_ values: SyntaxTypeSamples.Values) -> SyntaxCouplingReport {
        let types = (1...count).map { type("Type`\($0)", values) }
            .sorted { SyntaxTypeIdentity.precedes($0.identity, $1.identity) }
        let cycles = types.enumerated().map { offset, type in
            SyntaxCouplingReport.TypeCycle(number: offset + 1, members: [type.identity])
        }
        return SyntaxCouplingReport(
            types: types,
            typeEdges: [],
            typeCycles: cycles,
            moduleEdges: (1...count).map { pair("CouplingCore", "Lib\($0)", facts: 1, conditional: 1) },
            unresolvedExtensions: [],
            crossCheck: compared(items())
        )
    }

    /// Five `crossModule` pairs `A → B1` to `A → B5`, a `nestingFamily`
    /// cycle of `P` to `T`, and 55 unclassified test modules `T1` to `T55`.
    private static func items() -> [CrossCheckItem] {
        let crossed = (1...sameKind).map { number in
            CrossCheckItem(
                kind: .crossModule,
                detail: .indexPair(
                    .init(fromModule: "A", toModule: "B\(number)", edgeKind: "package", references: 1, files: 1)
                )
            )
        }
        let members = ["P", "Q", "R", "S", "T"].map { path in
            CrossCheckEndpoint(
                module: "CouplingCore",
                typePath: path,
                typeFile: "",
                kindClass: .nominal,
                localTo: nil,
                sharedBy: nil
            )
        }
        let long = CrossCheckItem(
            kind: .nestingFamily,
            detail: .cycle(.init(members: members, overlapping: []), side: .index)
        )
        let left = (1...count).map { number in
            CrossCheckItem(kind: .unclassified, detail: .testModule(.init(module: "T\(number)", syntaxEdges: number)))
        }
        return crossed + [long] + left
    }
}
