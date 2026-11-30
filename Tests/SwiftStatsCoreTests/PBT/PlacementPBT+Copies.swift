//
//  PlacementPBT+Copies.swift
//  SwiftStatsCoreTests
//
//  P6.2's examples of a clone copy's `containing` record, each mapped by
//  `CloneMapper` and read by `checkContaining`: a copy of a record's range
//  is contained by the least key of its range, a shorter twin's by the
//  twin, a child's by the child; twins drawn in an order that only the end
//  tie-break sorts out; and records that end together, as nested functions
//  of an unclosed source do, where only the start tie-break picks the
//  inner one.
//

@testable import SwiftStatsCore
import Testing

/// P6.2's examples of a copy's containing record.
extension PlacementPBT {
    @Test("""
        a copy is contained by the least key of its range, a shorter twin's by the twin, a child's by the child over \
        its longer twin and parent, and a type's by nothing
        """)
    func copiesContainedByInnermost() {
        let tied = Self.copies(of: CloneMapper(records: Self.tiedCase.records, parsed: [])
            .mapping(of: Self.cloneRun(of: Self.tiedCase)))
        let nested = Self.copies(of: CloneMapper(records: Self.testCase.records, parsed: [])
            .mapping(of: Self.cloneRun(of: Self.testCase)))
        let containing = { (copies: [CloneInstance], range: String) in
            copies.first { PlacementCase.text(of: $0.range) == range }?.containing
        }

        #expect(Self.checkContaining(Self.tiedCase, copies: tied))
        #expect(Self.checkContaining(Self.testCase, copies: nested))
        #expect(containing(tied, "2:1-2:13") == "Lib::!1 func run() [0]")
        #expect(containing(tied, "2:1-2:2") == "Lib::~2 func run() [0]")
        #expect(tied.contains { PlacementCase.text(of: $0.range) == "1:2-3:1" && $0.containing == nil })
        #expect(containing(nested, "4:5-4:17") == "Lib::func put(_: Int) -> Int / func help() [1]")
    }

    @Test("""
        a copy of a record's range with an equal twin before a longer one is contained by the equal twin, and a \
        shorter twin's copy by the shorter twin, though an equal twin is listed before it
        """)
    func copiesOfTwinPairs() {
        let pairs: [[TwinDraft.Shape]] = [[.equalBefore, .longer], [.shorter, .equalAfter]]
        let inputs = pairs.map { shapes in
            PlacementCase(draft: PlacementDraft(
                drafts: [Self.plainRoot],
                testRoots: 0,
                twins: shapes.map { TwinDraft(record: 0, shape: $0, isTest: false) },
                types: [],
                topLevelFile: 0,
                statements: 0
            ))
        }
        let copies = inputs.map { input in
            Self.copies(of: CloneMapper(records: input.records, parsed: []).mapping(of: Self.cloneRun(of: input)))
        }
        let containing = { (copies: [CloneInstance], range: String) in
            copies.first { PlacementCase.text(of: $0.range) == range }?.containing
        }

        #expect(Self.checkContaining(inputs[0], copies: copies[0]))
        #expect(Self.checkContaining(inputs[1], copies: copies[1]))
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
            .mapping(of: Self.cloneRun(spans: records.map { ($0.file, $0.range) }))
        let copies = Self.copies(of: mapping)

        #expect(records.map { "\($0.key) \(PlacementCase.text(of: $0.range))" } == [
            "Lib::func outer() 1:1-3:21", "Lib::func outer() / func inner() 2:5-3:21"
        ])
        #expect(copies.first { PlacementCase.text(of: $0.range) == "2:5-3:21" }?.containing
            == "Lib::func outer() / func inner()")
    }
}
