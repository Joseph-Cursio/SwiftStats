@testable import SwiftStatsCore
import Testing

/// Examples of the placement properties past design D9's two or three per
/// property, moved out of `PlacementPBT` so each keeps running outside the
/// property suites: P6.1's types sharing a start and a record's end twin,
/// each calling P6.1's check on the tie-break it names; P6.2's top-level
/// and test cases listed backwards, calling P6.2's order check, and its
/// clone copies of twin pairs and of records ending together, in
/// `PlacementExampleTests+Copies`, each calling or restating P6.2's
/// containing check, and a copy's wholes, calling its wholes check; and
/// P6.3's end at column 1, pinned as current
/// behaviour (design B21), outside P6.3's domain.
@Suite("Placement: more examples")
struct PlacementExampleTests {
    @Test("types sharing a start place by the earlier end, though the type ending later has the lesser name")
    func typeStartTiePlacesByEnd() {
        let input = PlacementPBT.typeStartCase
        let placed = PlacementPBT.roles.map { roles in
            let placement = PositionPlacement(
                records: input.records,
                types: input.types,
                topLevelLines: input.topLevelLines,
                fileScopedTypes: [:],
                roles: roles
            )
            return input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
        }

        #expect(PlacementPBT.checkPlaces(input, placed: placed))
        let points = input.points.map(\.testDescription)
        let place = { (text: String) in points.firstIndex(of: text).map { placed[0][$0] } }
        let types = input.types.map { "\($0.name) \(PlacementCase.text(of: $0.range))" }
        #expect(types == ["Box0 1:2-3:1", "Yyy0 1:2-2:14"])
        #expect(place("Sources/Lib/Shelf.swift:1:2") == .type("Lib::Yyy0"))
        #expect(place("Sources/Lib/Shelf.swift:2:14") == .type("Lib::Yyy0"))
        #expect(place("Sources/Lib/Shelf.swift:2:15") == .type("Lib::Box0"))
        #expect(RecordGen.placementLabels(of: input).contains(RecordGen.typeStartTie))
    }

    @Test("a record's end twin, starting a column later under a greater key, takes the positions both hold")
    func endTwinPlacesByStart() {
        let input = PlacementPBT.endTwinCase
        let placed = PlacementPBT.roles.map { roles in
            let placement = PositionPlacement(
                records: input.records,
                types: input.types,
                topLevelLines: input.topLevelLines,
                fileScopedTypes: [:],
                roles: roles
            )
            return input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
        }

        #expect(PlacementPBT.checkPlaces(input, placed: placed))
        let points = input.points.map(\.testDescription)
        let place = { (text: String) in points.firstIndex(of: text).map { placed[0][$0] } }
        let records = input.records.map { "\($0.key) \(PlacementCase.text(of: $0.range))" }
        #expect(records == ["Lib::func run() [0] 2:1-2:13", "Lib::~0 func run() [0] 2:2-2:13"])
        #expect(place("Sources/Lib/Shelf.swift:2:1") == .record("Lib::func run() [0]"))
        #expect(place("Sources/Lib/Shelf.swift:2:2") == .record("Lib::~0 func run() [0]"))
        #expect(place("Sources/Lib/Shelf.swift:2:13") == .record("Lib::~0 func run() [0]"))
        #expect(RecordGen.placementLabels(of: input).contains(RecordGen.endTie))
    }

    @Test("top-level code, test records and a type over a file, listed backwards, place, attach and map as listed")
    func mixedListedBackwards() {
        for input in [PlacementPBT.topLevelCase, PlacementPBT.testCase] {
            let order = PlacementOrder(input: input, keys: Array((0..<RecordGen.orderKeyCount).reversed()))
            let listings = [(input.records, input.types), (order.records, order.types)].map { records, types in
                let subjects = PlacementPBT.subjects(of: input, records: records, types: types)
                return PlacementPBT.Listing(
                    places: subjects.placements.flatMap { placement in
                        input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
                    },
                    locations: input.points.map { subjects.mapper.location(for: PlacementPBT.findingPlace(at: $0)) },
                    copies: PlacementPBT.copies(of: subjects.clones.mapping(of: PlacementPBT.cloneRun(of: input)))
                )
            }

            #expect(PlacementPBT.checkOrder(order, listed: listings[0], reordered: listings[1]))
            #expect(PlacementPBT.orderLabels(of: order).contains(PlacementPBT.reordered))
        }
    }

    @Test("""
        B21: an end at column 1 of the line after a record's last line leaves the span unmapped, and at column 1 of \
        its last line keeps it
        """)
    func columnOneEndPinned() {
        let range = SourceSpan(start: SourcePosition(line: 2, column: 1), end: SourcePosition(line: 6, column: 2))
        let record = PlacementCase.record(
            PlacementPBT.testCase.records[4],
            key: "Lib::func run()",
            parentKey: nil,
            range: range,
            role: .production
        )
        let placement = PositionPlacement(
            records: [record],
            types: [],
            topLevelLines: [:],
            fileScopedTypes: [:],
            roles: .every
        )
        let position = SourcePosition(line: 4, column: 1)

        let pastLine = placement.place(at: position, end: SourcePosition(line: 7, column: 1), in: RecordGen.files[0])
        let lastLine = placement.place(at: position, end: SourcePosition(line: 6, column: 1), in: RecordGen.files[0])

        // Current behaviour, kept until a producer writes column-1 ends: the
        // span's last character is the break ending line 6, which the
        // record, ending at 6:2, doesn't include; the position before the
        // end is 7:0, past 6:2, so the span is unmapped.
        #expect(pastLine == .unmapped(PositionPlacement.pastRecord))
        #expect(lastLine == .record("Lib::func run()"))
    }
}
