//
//  PlacementPBT+Order.swift
//  SwiftStatsCoreTests
//
//  P6.2: listing a placement case's records and types in another order
//  changes no placement of `PositionPlacement` (every role and production
//  records only; with no end, since an end only judges the record found,
//  P6.3), no attachment of
//  `FindingMapper` (design B26: equal spans resolve by the least key, not
//  the array's order) and no copy of `CloneMapper` (copies over every
//  record's and type's range, one class). Its check, the property, its
//  examples, and a meta-test that feeds a planted defect's attachments
//  (`FindingMapper` before B26's fix) to the check.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P6.2: the order of records and types changes no placement.
extension PlacementPBT {
    /// What the three subjects gave for one listing of a case.
    struct Listing {
        /// `PositionPlacement`'s places: for every role, then production
        /// records only, each point with no end.
        let places: [PositionPlacement.Place]
        /// `FindingMapper`'s attachment of each point.
        let locations: [FindingLocation]
        /// `CloneMapper`'s copies, in its order.
        let copies: [CloneInstance]
    }

    /// The three subjects over one listing of a case.
    struct Subjects {
        /// A placement for each of `roles`.
        let placements: [PositionPlacement]
        /// A finding mapper scanning both files.
        let mapper: FindingMapper
        /// A clone mapper with no parsed file.
        let clones: CloneMapper
    }

    /// A plain root with twins of its range on both sides of it, one
    /// listed before it with a key after its, one after it with a key
    /// before its, and types around it with twins named on both sides.
    static let equalTwinsCase = PlacementCase(draft: PlacementDraft(
        drafts: [plainRoot],
        testRoots: 0,
        twins: [
            TwinDraft(record: 0, shape: .equalAfter, isTest: false),
            TwinDraft(record: 0, shape: .equalBefore, isTest: false)
        ],
        types: [TypeDraft(root: 0, shape: .twinBefore), TypeDraft(root: 0, shape: .twinAfter)],
        topLevelFile: 0,
        statements: 0
    ))

    /// What P6.2's tally counts when the drawn order isn't the case's own.
    static let reordered = "records or types listed in another order"
    /// What it counts when the drawn order lists two records of one range,
    /// or two types of one range, the other way round from the case: only
    /// then can a tie broken by the array's order (design B26) show.
    static let tieSwapped = "records or types of one range listed in the other order"
    /// The classes P6.2 requires to fire at least once.
    static let orderAntecedents = [RecordGen.recordTie, RecordGen.typeTie, RecordGen.startTie, reordered, tieSwapped]

    /// The subjects over `records` and `types`, listed so, with `input`'s
    /// top-level statement lines: a placement for each of `roles`, a
    /// finding mapper scanning both files, and a clone mapper with no
    /// parsed file.
    static func subjects(
        of input: PlacementCase,
        records: [FunctionRecord],
        types: [TypeRecord]
    ) -> Subjects {
        let placements = roles.map { roles in
            PositionPlacement(
                records: records,
                types: types,
                topLevelLines: input.topLevelLines,
                fileScopedTypes: [:],
                roles: roles
            )
        }
        let mapper = FindingMapper(
            records: records,
            types: types,
            files: Set(RecordGen.files),
            topLevelLines: input.topLevelLines,
            fileScopedTypes: [:]
        )
        return Subjects(placements: placements, mapper: mapper, clones: CloneMapper(records: records, parsed: []))
    }

    /// A finding's place at `point`.
    static func findingPlace(at point: PlacementCase.Point) -> RawFinding.Place {
        RawFinding.Place(file: point.file, line: point.position.line, column: point.position.column)
    }

    /// The classes `order` falls in, for P6.2's tally: its case's,
    /// whether its order isn't the case's own, and whether it lists two
    /// records or two types of one range the other way round.
    static func orderLabels(of order: PlacementOrder) -> [String] {
        let input = order.input
        let moved = order.records.map(\.key) != input.records.map(\.key)
            || order.types.map(\.name) != input.types.map(\.name)
        let swapped = swapsTie(order, spans: input.records.map { "\($0.file) \(PlacementCase.text(of: $0.range))" })
            || swapsTie(order, spans: input.types.map { "\($0.file) \(PlacementCase.text(of: $0.range))" })
        return RecordGen.placementLabels(of: input) + (moved ? [reordered] : []) + (swapped ? [tieSwapped] : [])
    }

    /// Whether `order` lists two elements of one span the other way round
    /// from their case, given `spans`, each element's span in the case's
    /// order (its records' or its types').
    static func swapsTie(_ order: PlacementOrder, spans: [String]) -> Bool {
        let listed = order.reordered(Array(spans.indices))
        var slot = [Int](repeating: 0, count: spans.count)
        for (place, index) in listed.enumerated() {
            slot[index] = place
        }
        return Dictionary(grouping: spans.indices) { spans[$0] }.values.contains { indices in
            zip(indices, indices.dropFirst()).contains { slot[$0] > slot[$1] }
        }
    }

    /// A clone run that ran, with one subtree class whose copies are every
    /// record's and type's range of `input`, each end made exclusive as
    /// the tool writes it.
    static func cloneRun(of input: PlacementCase) -> CloneRun {
        let spans = input.records.map { ($0.file, $0.range) } + input.types.map { ($0.file, $0.range) }
        let copies = spans.map { file, range in
            CloneDetectorOutput.Instance(
                path: file,
                startLine: range.start.line,
                startColumn: range.start.column,
                endLine: range.end.line,
                endColumn: range.end.column + 1
            )
        }
        let clone = CloneDetectorOutput.Clone(fingerprint: "", mass: 1, lineSpan: 1, similarity: nil, instances: copies)
        return CloneRun(
            status: CollectorStatus(
                name: SwiftCloneDetectorAdapter.name,
                state: .ran,
                version: nil,
                reason: nil,
                options: []
            ),
            executable: nil,
            milliseconds: 0,
            fileListHash: "",
            outputs: [.subtree: CloneDetectorOutput(tool: "", version: "", duplicatedLines: 0, clones: [clone])]
        )
    }

    /// What each place of a listing's `places` is: the point and the
    /// roles, in `Listing`'s order.
    static func placeNames(of input: PlacementCase) -> [String] {
        roles.flatMap { roles in
            input.points.map { "\($0.testDescription) (\(name(of: roles)))" }
        }
    }

    /// The copies of `mapping`'s classes, in its order; none when the run
    /// gave no mapping.
    static func copies(of mapping: CloneMapping?) -> [CloneInstance] {
        mapping?.report.classes.flatMap(\.instances) ?? []
    }

    /// The first index at which `first` and `second` differ, and the text
    /// `<second's element>, not <first's>`; nil when they are equal.
    static func firstDifference<Element: Equatable>(
        _ first: [Element],
        _ second: [Element]
    ) -> (index: Int, text: String)? {
        guard first != second else {
            return nil
        }
        let index = zip(first, second).enumerated().first { $0.element.0 != $0.element.1 }?.offset
            ?? min(first.count, second.count)
        let describe = { (elements: [Element]) in index < elements.count ? "\(elements[index])" : "nothing" }
        return (index, "\(describe(second)), not \(describe(first))")
    }

    /// Whether `reordered`, what the subjects gave on `order`'s listing,
    /// is `listed`, what they gave on its case's own: the same places, the
    /// same attachments and the same copies, element by element. Records
    /// an issue for each subject that differs, at its first difference.
    static func checkOrder(_ order: PlacementOrder, listed: Listing, reordered: Listing) -> Bool {
        let input = order.input
        let names = placeNames(of: input)
        let points = input.points.map(\.testDescription)
        let name = { (names: [String], index: Int) in index < names.count ? names[index] : "past the end" }
        let breaches = [
            firstDifference(listed.places, reordered.places).map { "places \(name(names, $0.index)) on \($0.text)" },
            firstDifference(listed.locations, reordered.locations).map { difference in
                "attaches a finding at \(name(points, difference.index)) as \(difference.text)"
            },
            firstDifference(listed.copies, reordered.copies).map { "maps a copy as \($0.text)" }
        ]
        return report(breaches.compactMap(\.self), subject: "listing the records and types in another order")
    }

    /// The attachments a finding mapper that takes the first listed of
    /// the innermost records gives at `input`'s points, records listed as
    /// `records`: `FindingMapper` before B26's fix, a planted defect. Its
    /// types and files are left out (each point goes to its record or
    /// nowhere).
    static func firstListedLocations(_ input: PlacementCase, records: [FunctionRecord]) -> [FindingLocation] {
        input.points.map { point in
            let line = point.position.line
            let statements = input.topLevelLines[point.file] ?? []
            let holding = records.filter { record in
                record.file == point.file && record.range.start.line <= line && line <= record.range.end.line
                    && (record.kind != .topLevelCode || statements.contains(line))
            }
            let innermost = holding.min { lhs, rhs in
                lhs.range.start != rhs.range.start ? lhs.range.start > rhs.range.start : lhs.range.end < rhs.range.end
            }
            return FindingLocation(
                file: point.file,
                line: line,
                column: point.position.column,
                attachedTo: innermost == nil ? .file : .function,
                owner: innermost?.key
            )
        }
    }

    // MARK: P6.2

    /// Invariant: listing the records and types in another order changes
    /// no place `PositionPlacement` gives (every role and production only),
    /// no attachment `FindingMapper` gives and
    /// no copy `CloneMapper` maps.
    /// Why it holds: `PositionPlacement` and `FindingMapper` take the
    /// innermost by start, end and key (a type by name), a total order on
    /// distinct keys (PRD §6.1 and §7.9 state the key; §7.16 says only
    /// "innermost"; `FindingMapper` since B26's fix); `CloneMapper` sorts
    /// its records by file, start and key (`PackageScanner.recordOrder`),
    /// which fixes the order of a copy's `wholes`, and breaks ties for its
    /// `containing` record by start, end and key (§7.12 says only
    /// "innermost").
    /// Why it might not: keys are unique, as resolved keys are; a key
    /// shared by two records of one range would make the order show; the
    /// clone run is one class built from the case's ranges, with no parsed
    /// file (no token lines); a tie broken by the array's order shows only
    /// when the drawn order swaps the tied pair, which the tally requires.
    /// Oracle: metamorphic (the case's own order); planted defects:
    /// `FindingMapper`'s key tie-break dropped (B26 undone),
    /// `PositionPlacement`'s key tie-break dropped and `CloneMapper`'s
    /// record sort dropped, each detected in 20 of 20 runs (step 22); the
    /// first listed innermost record (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        """
        listing the records and types in another order changes no placement, no finding's attachment and no \
        clone copy's records
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func orderChangesNothing() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.placeRuns), input: RecordGen.placementOrders) { order in
            PBTTrace.note(order)
            Self.orderLabels(of: order).forEach(tally.fire)
            let input = order.input
            let listings = [(input.records, input.types), (order.records, order.types)].map { records, types in
                let subjects = Self.subjects(of: input, records: records, types: types)
                let places = subjects.placements.flatMap { placement in
                    input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
                }
                return Listing(
                    places: places,
                    locations: input.points.map { subjects.mapper.location(for: Self.findingPlace(at: $0)) },
                    copies: Self.copies(of: subjects.clones.mapping(of: Self.cloneRun(of: input)))
                )
            }
            if Self.checkOrder(order, listed: listings[0], reordered: listings[1]) == false {
                PBTTrace.firstFailure(order, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.orderAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("records and types of one range, listed backwards, place, attach and map as listed")
    func tiesListedBackwards() {
        let order = PlacementOrder(input: Self.equalTwinsCase, keys: Array((0..<RecordGen.orderKeyCount).reversed()))
        let input = order.input
        let listings = [(input.records, input.types), (order.records, order.types)].map { records, types in
            let subjects = Self.subjects(of: input, records: records, types: types)
            return Listing(
                places: subjects.placements.flatMap { placement in
                    input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
                },
                locations: input.points.map { subjects.mapper.location(for: Self.findingPlace(at: $0)) },
                copies: Self.copies(of: subjects.clones.mapping(of: Self.cloneRun(of: input)))
            )
        }

        #expect(Self.checkOrder(order, listed: listings[0], reordered: listings[1]))
        #expect(order.records.map(\.key) == input.records.map(\.key).reversed())
        #expect(Self.orderLabels(of: order).contains(Self.tieSwapped))
        #expect(listings[1].locations.compactMap(\.owner).contains("Lib::!1 func run() [0]"))
        #expect(listings[1].locations.compactMap(\.owner).contains("Lib::~0 func run() [0]") == false)
    }

    @Test("top-level code, test records and a type over a file, listed backwards, place, attach and map as listed")
    func mixedListedBackwards() {
        for input in [Self.topLevelCase, Self.testCase] {
            let order = PlacementOrder(input: input, keys: Array((0..<RecordGen.orderKeyCount).reversed()))
            let listings = [(input.records, input.types), (order.records, order.types)].map { records, types in
                let subjects = Self.subjects(of: input, records: records, types: types)
                return Listing(
                    places: subjects.placements.flatMap { placement in
                        input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
                    },
                    locations: input.points.map { subjects.mapper.location(for: Self.findingPlace(at: $0)) },
                    copies: Self.copies(of: subjects.clones.mapping(of: Self.cloneRun(of: input)))
                )
            }

            #expect(Self.checkOrder(order, listed: listings[0], reordered: listings[1]))
            #expect(Self.orderLabels(of: order).contains(Self.reordered))
        }
    }

    @Test("P6.2's check detects a planted defect: findings attached to the first listed of the innermost records")
    func orderCheckDetectsFirstListed() {
        let order = PlacementOrder(input: Self.equalTwinsCase, keys: Array((0..<RecordGen.orderKeyCount).reversed()))
        let listed = Listing(
            places: [],
            locations: Self.firstListedLocations(order.input, records: order.input.records),
            copies: []
        )
        let moved = Listing(
            places: [],
            locations: Self.firstListedLocations(order.input, records: order.records),
            copies: []
        )

        PlantedDefect.expectDetected("findings attached to the first listed record", sourceLocation: #_sourceLocation) {
            Self.checkOrder(order, listed: listed, reordered: moved)
        }
    }
}
