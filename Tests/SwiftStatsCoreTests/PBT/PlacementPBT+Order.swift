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
//  record's and type's range, one class); each finding goes to the record
//  whose lines hold its line (top-level code only on its statement
//  lines), else the type, else its file, and each copy's `containing`
//  record is the one holding it; each the one that starts last, then ends
//  first, then has the least key (a type's name); and each copy's `wholes`
//  are the records it covers, by start, then key. The subjects, the case
//  labels, the property, its examples, and meta-tests that feed planted
//  defects' attachments (`FindingMapper` before B26's fix; its end
//  tie-break reversed) and copies (the outermost holder named) to the
//  checks; the checks and the planted defects are in
//  `PlacementPBT+OrderChecks.swift` and `PlacementPBT+Wholes.swift`, and
//  more examples, of mixed cases
//  listed backwards and of copies' `containing` records, in
//  `PlacementExampleTests.swift` and `PlacementExampleTests+Copies.swift`.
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
            TwinDraft(record: 0, shape: .equalAfter, isTest: false, keysAgree: false),
            TwinDraft(record: 0, shape: .equalBefore, isTest: false, keysAgree: false)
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
    static let orderAntecedents = [
        RecordGen.recordTie, RecordGen.typeTie, RecordGen.startTie, RecordGen.endTie, RecordGen.longerKeyedAfter,
        reordered, tieSwapped
    ]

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
        cloneRun(spans: input.records.map { ($0.file, $0.range) } + input.types.map { ($0.file, $0.range) })
    }

    /// A clone run that ran, with one subtree class whose copies are
    /// `spans`, each a file and a range, each end made exclusive as the
    /// tool writes it.
    static func cloneRun(spans: [(file: String, range: SourceSpan)]) -> CloneRun {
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

    // MARK: P6.2

    /// Invariant: listing the records and types in another order changes
    /// no place `PositionPlacement` gives (every role and production only),
    /// no attachment `FindingMapper` gives and no copy `CloneMapper` maps;
    /// a finding goes to the record whose lines hold its line (top-level
    /// code only on its statement lines), else the type, else its file;
    /// and `CloneMapper` maps a copy at each record's and type's range,
    /// whose `containing` record is the one holding it; each the one that
    /// starts last, then ends first, then has the least key; and each
    /// copy's `wholes` are the records its range covers whole, nested ones
    /// included, by start, then key.
    /// Why it holds: `PositionPlacement` and `FindingMapper` take the
    /// innermost by start, end and key (a type by name), a total order on
    /// distinct keys (PRD §6.1 and §7.9 state the key; §7.16 says only
    /// "innermost"; `FindingMapper` since B26's fix); `CloneMapper` sorts
    /// its records by file, start and key (`PackageScanner.recordOrder`),
    /// which fixes the order of a copy's `wholes` (`CloneInstance.wholes`:
    /// "in source order"), and breaks ties for its
    /// `containing` record by start, end and key (§7.12 says only
    /// "innermost"); `FindingMapper`'s header ("innermost is the latest
    /// start, then the earliest end, then the least key"); `CloneMapper`'s
    /// header ("`containing` is the innermost record holding the copy").
    /// Why it might not: keys are unique, as resolved keys are; a key
    /// shared by two records of one range would make the order show; the
    /// clone run is one class built from the case's ranges, with no parsed
    /// file (no token lines); a tie broken by the array's order shows only
    /// when the drawn order swaps the tied pair, which the tally requires;
    /// a copy is a record's or type's own range, so the holders nested,
    /// tied and sharing a start or an end are records nested, twins and the
    /// record a twin shares a start or an end with.
    /// Oracle: metamorphic (the case's own order); planted defects:
    /// `FindingMapper`'s key tie-break dropped (B26 undone),
    /// `PositionPlacement`'s key tie-break dropped and `CloneMapper`'s
    /// record sort dropped, each detected in 20 of 20 runs (step 22), and
    /// `CloneMapper`'s outermost holder, end tie-break reversed and key
    /// tie-break reversed, each in 20 of 20 (review), and `FindingMapper`'s
    /// end tie-break reversed, in 20 of 20 (review), and `CloneMapper`'s
    /// start tie-break skipped and its mapping dropped, each in 20 of 20
    /// (SwiftMutator, review), and its end tie-break moving to any other
    /// end (154:38), in 20 of 20 (hardening PR, at 50 runs and again at
    /// 200; 11 of 20 before a twin's key could agree with its end), and a
    /// file's records sorted by key alone (PackageScanner 56:46), which
    /// lists a child's key before its parent's in a copy's `wholes`,
    /// detected by the wholes check alone, in 20 of 20 (decisions PR, at
    /// 200 runs: every listing gives the same wrong copies, so the order
    /// law can't see it); the
    /// first listed innermost record, the longer of two records sharing a
    /// start, the outermost holder as a copy's containing record, and a
    /// copy's wholes listed by key alone (meta-tests).
    /// The order law is metamorphic; attachments, `containing` and `wholes`
    /// are checked by postconditions.
    /// Tier: Strict (stop-ship).
    @Test(
        """
        listing the records and types in another order changes no placement, no finding's attachment and no \
        clone copy's records, each finding and copy goes to the innermost record holding it, and each copy lists \
        the records it covers by start, then key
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
            let kept = [
                Self.checkOrder(order, listed: listings[0], reordered: listings[1]),
                Self.checkAttachments(input, locations: listings[1].locations),
                Self.checkContaining(input, copies: listings[1].copies),
                Self.checkWholes(input, copies: listings[1].copies)
            ]
            if kept.contains(false) {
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

    @Test("""
        a finding attaches to the record of its line that starts last and ends first, though one sharing its start \
        has the lesser key, else to the type of its line, else to its file
        """)
    func findingsAttachToInnermost() {
        let input = Self.testCase
        let mapper = FindingMapper(
            records: input.records,
            types: input.types,
            files: Set(RecordGen.files),
            topLevelLines: input.topLevelLines,
            fileScopedTypes: [:]
        )
        let locations = input.points.map { mapper.location(for: Self.findingPlace(at: $0)) }
        let owner = { (text: String) in
            input.points.firstIndex { $0.testDescription == text }.flatMap { locations[$0].owner }
        }

        #expect(Self.checkAttachments(input, locations: locations))
        #expect(owner("Sources/Lib/Shelf.swift:4:5") == "Lib::func put(_: Int) -> Int / func help() [1]")
        let deep = "Lib::func put(_: Int) -> Int / func help(_: Int) / func deep() [3]"
        #expect(owner("Sources/Lib/Shelf.swift:8:9") == deep)
        #expect(owner("Sources/Lib/Shelf.swift:1:2") == "Lib::Box0")
        #expect(owner("Sources/Lib/Shelf.swift:0:1") == nil)
    }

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

    @Test("P6.2's attachment check detects a planted defect: a finding attached to the longer of two sharing a start")
    func attachmentCheckDetectsLongerFirst() {
        PlantedDefect.expectDetected("the longer record taken", sourceLocation: #_sourceLocation) {
            Self.checkAttachments(Self.testCase, locations: Self.longerFirstLocations(Self.testCase))
        }
    }

    @Test("P6.2's containing check detects a planted defect: a copy's outermost holder named as its containing record")
    func containingCheckDetectsOutermost() {
        let input = Self.testCase
        let mapping = CloneMapper(records: input.records, parsed: []).mapping(of: Self.cloneRun(of: input))
        let copies = Self.copies(of: mapping)

        PlantedDefect.expectDetected("the outermost holder named", sourceLocation: #_sourceLocation) {
            Self.checkContaining(input, copies: Self.outermostContaining(copies, in: input))
        }
    }
}
