//
//  PlacementExampleTests+Copies.swift
//  SwiftStatsCoreTests
//
//  P6.2's examples of a clone copy's `containing` record, each mapped by
//  `CloneMapper`: twins drawn in an order that only the end tie-break
//  sorts out, read by `PlacementPBT.checkContaining`; and records that end
//  together, as nested functions of an unclosed source do, where only the
//  start tie-break picks the inner one; and a copy's `wholes`, a parent
//  before its child though the child's key sorts first, read by
//  `PlacementPBT.checkWholes`. Moved out of `PlacementPBT`, past
//  design D9's examples of P6.2, so they keep running outside the property
//  suites; P6.2's example of the least key, the shorter twin and the child
//  holding a copy stays in `PlacementPBT+Order.swift`.
//

@testable import SwiftStatsCore
import Testing

/// P6.2's examples of a copy's containing record and its wholes.
extension PlacementExampleTests {
    @Test("""
        a copy of a record's range with an equal twin before a longer one is contained by the equal twin, and a \
        shorter twin's copy by the shorter twin, though an equal twin is listed before it
        """)
    func copiesOfTwinPairs() {
        let pairs: [[TwinDraft.Shape]] = [[.equalBefore, .longer], [.shorter, .equalAfter]]
        let inputs = pairs.map { shapes in
            PlacementCase(draft: PlacementDraft(
                drafts: [PlacementPBT.plainRoot],
                testRoots: 0,
                twins: shapes.map { TwinDraft(record: 0, shape: $0, isTest: false, keysAgree: false) },
                types: [],
                topLevelFile: 0,
                statements: 0
            ))
        }
        let copies = inputs.map { input in
            PlacementPBT.copies(
                of: CloneMapper(records: input.records, parsed: []).mapping(of: PlacementPBT.cloneRun(of: input))
            )
        }
        let containing = { (copies: [CloneInstance], range: String) in
            copies.first { PlacementCase.text(of: $0.range) == range }?.containing
        }

        #expect(PlacementPBT.checkContaining(inputs[0], copies: copies[0]))
        #expect(PlacementPBT.checkContaining(inputs[1], copies: copies[1]))
        #expect(containing(copies[0], "2:1-2:13") == "Lib::!0 func run() [0]")
        #expect(containing(copies[1], "2:1-2:2") == "Lib::~0 func run() [0]")
    }

    @Test("""
        in an unclosed source, where a nested function ends with the one around it, a copy of the nested one's \
        range is contained by the nested one, which starts later
        """)
    func copyOfRecordsEndingTogether() {
        let records = CollectorHarness.collect("func outer() {\n    func inner() {\n        let value = 1\n")
        let mapping = CloneMapper(records: records, parsed: [])
            .mapping(of: PlacementPBT.cloneRun(spans: records.map { ($0.file, $0.range) }))
        let copies = PlacementPBT.copies(of: mapping)

        #expect(records.map { "\($0.key) \(PlacementCase.text(of: $0.range))" } == [
            "Lib::func outer() 1:1-3:21", "Lib::func outer() / func inner() 2:5-3:21"
        ])
        #expect(copies.first { PlacementCase.text(of: $0.range) == "2:5-3:21" }?.containing
            == "Lib::func outer() / func inner()")
    }

    @Test("""
        a copy lists the records it covers whole by start, then key: a parent before its child, though the child's \
        key sorts first, records of one start by key, and not a longer twin it holds only part of
        """)
    func copyWholesInSourceOrder() {
        let input = PlacementPBT.testCase
        let copies = PlacementPBT.copies(
            of: CloneMapper(records: input.records, parsed: []).mapping(of: PlacementPBT.cloneRun(of: input))
        )
        let wholes = { (range: String) in copies.first { PlacementCase.text(of: $0.range) == range }?.wholes }

        #expect(PlacementPBT.checkWholes(input, copies: copies))
        #expect(wholes("2:1-14:2") == [
            "Lib::func put(_: Int) -> Int [0]",
            "Lib::!0 func put(_: Int) -> Int / func help() [1]",
            "Lib::func put(_: Int) -> Int / func help() [1]",
            "Lib::func put(_: Int) -> Int / func help(_: Int) [2]",
            "Lib::func put(_: Int) -> Int / func help(_: Int) / func deep() [3]"
        ])
        #expect(wholes("4:5-4:17") == ["Lib::func put(_: Int) -> Int / func help() [1]"])
    }
}
