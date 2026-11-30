//
//  PlacementPBT+Copies.swift
//  SwiftStatsCoreTests
//
//  P6.2's examples of a clone copy's `containing` record, each mapped by
//  `CloneMapper` and read by `checkContaining`: a copy of a record's range
//  is contained by the least key of its range, a shorter twin's by the
//  twin, a child's by the child.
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
}
