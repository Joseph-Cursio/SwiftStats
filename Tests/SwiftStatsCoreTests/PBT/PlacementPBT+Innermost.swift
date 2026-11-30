//
//  PlacementPBT+Innermost.swift
//  SwiftStatsCoreTests
//
//  P6.1: `place(at:end:in:)` with no end puts each position on a record of
//  its roles holding it, with no such holder strictly inside it and the
//  least key of its range, top-level code only on its statement lines;
//  else on the innermost type holding it, the least name of its range;
//  else on its file. Checked by postconditions (design D12). Its check,
//  its examples, and a meta-test that feeds planted defects' places (the
//  outermost holder, the first listed holder of a range, a type's end
//  ignored) to the check; the property itself is in `PlacementPBT.swift`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P6.1: a position goes to its innermost holder.
extension PlacementPBT {
    /// The classes P6.1 requires to fire at least once.
    static let placeAntecedents = [
        RecordGen.recordTie, RecordGen.startTie, RecordGen.endTie, RecordGen.statementLine, RecordGen.offStatement,
        RecordGen.typeOnly, RecordGen.typeTie, RecordGen.typeStartTie, RecordGen.testHolder, RecordGen.fileOnly
    ]

    /// A plain root with a type around it and a twin of that type's start
    /// ending one column past the root, named after it: only the type end
    /// tie-break, not the names, picks the twin.
    static let typeStartCase = PlacementCase(draft: PlacementDraft(
        drafts: [plainRoot],
        testRoots: 0,
        twins: [],
        types: [TypeDraft(root: 0, shape: .startTwin)],
        topLevelFile: 0,
        statements: 0
    ))

    /// A plain root with a twin of its end, starting one column after it
    /// under a key after its: only the start tie-break, not the keys, picks
    /// the twin.
    static let endTwinCase = PlacementCase(draft: PlacementDraft(
        drafts: [plainRoot],
        testRoots: 0,
        twins: [TwinDraft(record: 0, shape: .endTwin, isTest: false)],
        types: [],
        topLevelFile: 0,
        statements: 0
    ))

    /// What placing `point` on `key`, a record no holder of `roles` has,
    /// breaks: the key names no record of the file, one the roles leave
    /// out, top-level code off its statement lines, or one whose range
    /// doesn't hold the position.
    static func unheld(
        _ key: String,
        at point: PlacementCase.Point,
        roles: PositionPlacement.Roles,
        in input: PlacementCase
    ) -> String {
        guard let record = input.record(keyed: key, in: point.file) else {
            return "on \(key), no record of its file"
        }
        if roles == .production, record.role != .production {
            return "on \(key), a \(record.role.rawValue) record production placement leaves out"
        }
        if record.kind == .topLevelCode, PlacementCase.holds(record.range, point.position) {
            return "on top-level code off its statement lines"
        }
        return "on \(key), whose range \(PlacementCase.text(of: record.range)) doesn't hold it"
    }

    /// What `place`, where the placement of `roles` put `point` of `input`
    /// with no end, breaks of P6.1's postconditions; empty when it keeps
    /// them all.
    static func placeBreaches(
        _ place: PositionPlacement.Place,
        at point: PlacementCase.Point,
        roles: PositionPlacement.Roles,
        in input: PlacementCase
    ) -> [String] {
        let holders = input.holders(of: point, roles: roles)
        let types = input.typesHolding(point)
        switch place {
        case .record(let key):
            guard let found = holders.first(where: { $0.key == key }) else {
                return [unheld(key, at: point, roles: roles, in: input)]
            }
            let inner = holders.first { found.range.contains($0.range) && $0.range != found.range }
            let least = holders.filter { $0.range == found.range }.map(\.key).min() ?? key
            return [
                inner.map { "on \(key) though \($0.key) holds it strictly inside" },
                least == key ? nil : "on \(key), not the least key of its range, \(least)"
            ]
            .compactMap(\.self)

        case .type(let text):
            let held = holders.first.map { "on type \(text) though \($0.key) holds it" }
            guard let found = types.first(where: { owner(of: $0) == text }) else {
                return [held, "on type \(text), which doesn't hold it"].compactMap(\.self)
            }
            let inner = types.first { found.range.contains($0.range) && $0.range != found.range }
            let least = types.filter { $0.range == found.range }.map(\.name).min() ?? found.name
            return [
                held,
                inner.map { "on type \(text) though type \($0.name) holds it strictly inside" },
                least == found.name ? nil : "on type \(text), not the least name of its range, \(least)"
            ]
            .compactMap(\.self)

        case .file:
            return [
                holders.first.map { "on its file though \($0.key) holds it" },
                types.first.map { "on its file though type \($0.name) holds it" }
            ]
            .compactMap(\.self)

        case .unmapped(let reason):
            return ["unmapped (\(reason)) with no end given"]
        }
    }

    /// Whether `placed`, the places of `input`'s points on every role and
    /// then on production records only (`roles`' order), keep P6.1: each
    /// on a holder of its roles with no holder strictly inside it and the
    /// least key of its range (top-level code only on a statement line),
    /// else on the innermost type holding it, least name first, else on
    /// its file. Records an issue for each breach, the first few by name.
    static func checkPlaces(_ input: PlacementCase, placed: [[PositionPlacement.Place]]) -> Bool {
        var breaches: [String] = []
        if placed.count != roles.count {
            breaches.append("gives \(placed.count) placements, not \(roles.count)")
        }
        for (roles, places) in zip(roles, placed) {
            guard places.count == input.points.count else {
                breaches.append("gives \(places.count) places for \(input.points.count) positions")
                continue
            }
            for (point, place) in zip(input.points, places) {
                breaches += placeBreaches(place, at: point, roles: roles, in: input).map { breach in
                    "places \(point.testDescription) (\(name(of: roles))) \(breach)"
                }
            }
        }
        return report(breaches, subject: "placing positions")
    }

    /// `input`'s points placed by `plant`, a planted defect, for each of
    /// `roles`.
    static func planted(
        _ input: PlacementCase,
        by plant: (PlacementCase.Point, PositionPlacement.Roles) -> PositionPlacement.Place
    ) -> [[PositionPlacement.Place]] {
        roles.map { roles in input.points.map { plant($0, roles) } }
    }

    /// Where `point` goes when no record holds it: the innermost type
    /// holding it, least name first, else its file. The planted defects
    /// below share it, so only their choice of record is planted.
    static func typeOrFile(_ input: PlacementCase, _ point: PlacementCase.Point) -> PositionPlacement.Place {
        let innermost = input.typesHolding(point).min { lhs, rhs in
            if lhs.range.start != rhs.range.start {
                return lhs.range.start > rhs.range.start
            }
            return lhs.range.end != rhs.range.end ? lhs.range.end < rhs.range.end : lhs.name < rhs.name
        }
        return innermost.map { .type(owner(of: $0)) } ?? .file
    }

    /// Where a placement that takes the first listed holder of a range
    /// puts `point`, a planted defect: its innermost record by start and
    /// end alone, else as `typeOrFile(_:_:)`.
    static func firstListed(
        _ input: PlacementCase,
        _ point: PlacementCase.Point,
        _ roles: PositionPlacement.Roles
    ) -> PositionPlacement.Place {
        let holders = input.holders(of: point, roles: roles)
        let innermost = holders.min { lhs, rhs in
            lhs.range.start != rhs.range.start ? lhs.range.start > rhs.range.start : lhs.range.end < rhs.range.end
        }
        return innermost.map { .record($0.key) } ?? typeOrFile(input, point)
    }

    /// Where a placement that takes the outermost holder puts `point`, a
    /// planted defect: the holder starting first, else as
    /// `typeOrFile(_:_:)`.
    static func outermost(
        _ input: PlacementCase,
        _ point: PlacementCase.Point,
        _ roles: PositionPlacement.Roles
    ) -> PositionPlacement.Place {
        let holders = input.holders(of: point, roles: roles)
        return holders.min { $0.range.start < $1.range.start }.map { .record($0.key) } ?? typeOrFile(input, point)
    }

    /// Where a placement that ignores a type's end puts `point`, a planted
    /// defect: its record as `firstListed(_:_:_:)` finds it, else the type
    /// holding it that starts last, least name first, else its file.
    static func typeEndIgnored(
        _ input: PlacementCase,
        _ point: PlacementCase.Point,
        _ roles: PositionPlacement.Roles
    ) -> PositionPlacement.Place {
        if case .record(let key) = firstListed(input, point, roles) {
            return .record(key)
        }
        let type = input.typesHolding(point).min { lhs, rhs in
            lhs.range.start != rhs.range.start ? lhs.range.start > rhs.range.start : lhs.name < rhs.name
        }
        return type.map { .type(owner(of: $0)) } ?? .file
    }

    // MARK: P6.1, examples

    @Test("records of one range place by the least key, and types of one range by the least name, either listed first")
    func tiesPlaceByKey() {
        let input = Self.tiedCase
        let placed = Self.roles.map { roles in
            let placement = PositionPlacement(
                records: input.records,
                types: input.types,
                topLevelLines: input.topLevelLines,
                fileScopedTypes: [:],
                roles: roles
            )
            return input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
        }

        #expect(Self.checkPlaces(input, placed: placed))
        let points = input.points.map(\.testDescription)
        let place = { (text: String) in points.firstIndex(of: text).map { placed[0][$0] } }
        #expect(place("Sources/Lib/Shelf.swift:2:1") == .record("Lib::~2 func run() [0]"))
        #expect(place("Sources/Lib/Shelf.swift:2:13") == .record("Lib::!1 func run() [0]"))
        #expect(place("Sources/Lib/Shelf.swift:1:2") == .type("Lib::Aaa0"))
        #expect(RecordGen.placementLabels(of: input).contains(RecordGen.typeTie))
    }

    @Test("types sharing a start place by the earlier end, though the type ending later has the lesser name")
    func typeStartTiePlacesByEnd() {
        let input = Self.typeStartCase
        let placed = Self.roles.map { roles in
            let placement = PositionPlacement(
                records: input.records,
                types: input.types,
                topLevelLines: input.topLevelLines,
                fileScopedTypes: [:],
                roles: roles
            )
            return input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
        }

        #expect(Self.checkPlaces(input, placed: placed))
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
        let input = Self.endTwinCase
        let placed = Self.roles.map { roles in
            let placement = PositionPlacement(
                records: input.records,
                types: input.types,
                topLevelLines: input.topLevelLines,
                fileScopedTypes: [:],
                roles: roles
            )
            return input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
        }

        #expect(Self.checkPlaces(input, placed: placed))
        let points = input.points.map(\.testDescription)
        let place = { (text: String) in points.firstIndex(of: text).map { placed[0][$0] } }
        let records = input.records.map { "\($0.key) \(PlacementCase.text(of: $0.range))" }
        #expect(records == ["Lib::func run() [0] 2:1-2:13", "Lib::~0 func run() [0] 2:2-2:13"])
        #expect(place("Sources/Lib/Shelf.swift:2:1") == .record("Lib::func run() [0]"))
        #expect(place("Sources/Lib/Shelf.swift:2:2") == .record("Lib::~0 func run() [0]"))
        #expect(place("Sources/Lib/Shelf.swift:2:13") == .record("Lib::~0 func run() [0]"))
        #expect(RecordGen.placementLabels(of: input).contains(RecordGen.endTie))
    }

    @Test("top-level code holds only its statement lines, and a root declared between them holds its own")
    func topLevelOnStatementLines() {
        let input = Self.topLevelCase
        let placed = Self.roles.map { roles in
            let placement = PositionPlacement(
                records: input.records,
                types: input.types,
                topLevelLines: input.topLevelLines,
                fileScopedTypes: [:],
                roles: roles
            )
            return input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
        }

        #expect(Self.checkPlaces(input, placed: placed))
        let points = input.points.map(\.testDescription)
        let place = { (text: String) in points.firstIndex(of: text).map { placed[1][$0] } }
        let topLevel = PositionPlacement.Place.record("Lib::<top-level code> @ Sources/Lib/Shelf.swift")
        #expect(input.topLevelLines == ["Sources/Lib/Shelf.swift": [1, 5]])
        #expect(place("Sources/Lib/Shelf.swift:1:1") == topLevel)
        #expect(place("Sources/Lib/Shelf.swift:2:1") == .record("Lib::func run() [0]"))
        #expect(place("Sources/Lib/Shelf.swift:3:1") == .file)
        #expect(place("Sources/Lib/Shelf.swift:5:1") == topLevel)
        #expect(place("Sources/Lib/Shelf.swift:5:11") == .file)
    }

    @Test("production placement passes over test records to the type around them, and over a test twin to its record")
    func productionSkipsTests() {
        let input = Self.testCase
        let placed = Self.roles.map { roles in
            let placement = PositionPlacement(
                records: input.records,
                types: input.types,
                topLevelLines: input.topLevelLines,
                fileScopedTypes: [:],
                roles: roles
            )
            return input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
        }

        #expect(Self.checkPlaces(input, placed: placed))
        let points = input.points.map(\.testDescription)
        let index = points.firstIndex(of: "Sources/Lib/Shelf.swift:2:1")
        #expect(index.map { placed[0][$0] } == .record("Lib::func put(_: Int) -> Int [0]"))
        #expect(index.map { placed[1][$0] } == .type("Lib::Box0"))
        let child = points.firstIndex(of: "Sources/Lib/Shelf.swift:4:5")
        #expect(child.map { placed[0][$0] } == .record("Lib::func put(_: Int) -> Int / func help() [1]"))
        #expect(child.map { placed[1][$0] } == .type("Lib::Box0"))
        let twinned = points.firstIndex(of: "Sources/Lib/Shelf.swift:16:1")
        #expect(twinned.map { placed[0][$0] } == .record("Lib::!1 func run() [4]"))
        #expect(twinned.map { placed[1][$0] } == .record("Lib::func run() [4]"))
    }

    @Test("""
        P6.1's check detects planted defects: the outermost holder taken, the first listed of one range, and a type's \
        end ignored
        """)
    func placeCheckDetectsDefects() {
        PlantedDefect.expectDetected("the outermost holder taken", sourceLocation: #_sourceLocation) {
            let placed = Self.planted(Self.testCase) { Self.outermost(Self.testCase, $0, $1) }
            return Self.checkPlaces(Self.testCase, placed: placed)
        }
        PlantedDefect.expectDetected("the first listed holder of a range taken", sourceLocation: #_sourceLocation) {
            let placed = Self.planted(Self.tiedCase) { Self.firstListed(Self.tiedCase, $0, $1) }
            return Self.checkPlaces(Self.tiedCase, placed: placed)
        }
        PlantedDefect.expectDetected("a type's end ignored", sourceLocation: #_sourceLocation) {
            let placed = Self.planted(Self.typeStartCase) { Self.typeEndIgnored(Self.typeStartCase, $0, $1) }
            return Self.checkPlaces(Self.typeStartCase, placed: placed)
        }
    }
}
