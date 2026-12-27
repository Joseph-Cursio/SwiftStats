//
//  CrossCheckFactsGen+TestEdges.swift
//  SwiftStatsCoreTests
//
//  A test target's own edge in `CrossCheckFactsGen` (M7b, design §6.2.3,
//  §6.3 row 10): `Helper` naming `Stub`, both types of `CoreTests`. The
//  edge is out of the index's scope, so it is no edge item, and it counts
//  once in its target's `testModules` item although both its ends are that
//  target's. SwiftCodeMetrics' type edges stay in one module, so this is
//  the only form a scan gives. The drawn edges from `Helper` all name a
//  production type, which is synthetic. `Stub` is always on the syntax
//  side, never in the index, and in no other draw. A cycle of test types
//  isn't drawn.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The second test type, at the pool's end.
    static let testTypes = [CrossCheckSamples.nominal("CoreTests", "Stub")]
    /// The draws of `testTypes`.
    static let testTypeDraws = testTypes.map { _ in TypeDraw(onSyntax: true, usrs: 0, underIf: false) }
    /// `Helper`'s place in the pool.
    static let helperPlace = 8
    /// `Stub`'s place in the pool, after the owners' types.
    static let stubPlace = ownerStart + ownerTypes.count
    /// How often the test edge is drawn. The drawn edges alone give a
    /// `testModules` item in about 110 of 1,000 draws, and items of every
    /// family in 55, under the 68 that 300 runs ask for (design D14 with a
    /// margin of a half); and where a quarter of the draws compare nothing,
    /// 200 runs ask for 101 of 1,000.
    static let testEdgeRate: Float = 0.15

    /// The label of a `testModules` item counting an edge whose two ends are
    /// its target's.
    static let ownTestEdge = "a testModules item with an edge between the target's own types"

    /// What is drawn in one decision each: the edges of the types there for
    /// their names, then the test edge; and the rows of a key's two spellings
    /// (`spelledRows`).
    static let singleDraws = zip(nameEdges, Gen.bool(testEdgeRate), spelledRows).map { named, tested, rows in
        (edges: named + (tested ? [
            EdgeDraw(
                source: helperPlace,
                target: stubPlace,
                kind: "stored_property",
                aliasOnly: false,
                detail: .plain
            )
        ] : []), rows: rows)
    }

    /// The test label `facts` reach, given the reference's `items`.
    static func testLabels(of facts: CrossCheckReference.Facts, items: [CrossCheckReference.Item]) -> Set<String> {
        let stub = referenceIdentity(pool[stubPlace], in: CrossCheckFacts())
        guard facts.syntaxEdges.contains(where: { $0.target == stub }),
              items.contains(where: { $0.family == .testModules && $0.key == [stub.key.module] }) else {
            return []
        }
        return [ownTestEdge]
    }
}
