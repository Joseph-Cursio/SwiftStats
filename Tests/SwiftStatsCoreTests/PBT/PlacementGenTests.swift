import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What P6.1 to P6.4 draw (design §3, D14): placement cases built from
/// drafts as `PlacementCase` lays them out, valid for every draw, and,
/// from a fixed seed, how often a case reaches each class, P6.3's end
/// classes included. The counts hold under this engine's generator code
/// and this standard library; a change to either, or to a pool or range
/// in `RecordGen`, redraws them.
@Suite("Placement generator")
struct PlacementGenTests {
    /// The cases each meta-test draws: D14's thousand, since a case is
    /// built from decisions alone.
    static let draws = 1_000
    /// The cases the end classes' meta-test draws: fewer than design D14's
    /// thousand, which took 2.0 s serially (load average 4.5 to 3.4), since
    /// each is placed on both roles at every point, with and without ends.
    /// Four hundred take 0.78 s (load average 4.2) and four hundred and
    /// fifty 0.87 s (3.2 to 2.5), so this is the largest round count within
    /// 0.8 s, which leaves a fifth of a generator meta-test's 1 s for load
    /// and noise.
    static let endDraws = 400

    /// What breaks a case's validity: a key used twice, a record's range
    /// reversed, a statement line inside a root or off an odd line, top-
    /// level code not running from its first to its last statement line,
    /// a type not holding its root, a twin sharing neither a record's
    /// start nor its end, or a position missing at a record's or type's
    /// start or end.
    static func problems(of input: PlacementCase) -> [String] {
        var problems: [String] = []
        if Set(input.records.map(\.key)).count < input.records.count {
            problems.append("a key is used twice")
        }
        for record in input.records where record.range.end < record.range.start {
            problems.append("\(record.key) ends before it starts")
        }
        let roots = input.records.filter { $0.parentKey == nil && $0.kind != .topLevelCode }
        for (file, lines) in input.topLevelLines {
            for line in lines where line.isMultiple(of: 2) || roots.contains(where: { root in
                root.file == file && root.range.start.line < line && line < root.range.end.line
            }) {
                problems.append("statement line \(file):\(line) is even or inside a root")
            }
            let code = input.records.first { $0.kind == .topLevelCode && $0.file == file }
            if code?.range.start.line != lines.min() || code?.range.end.line != lines.max() {
                problems.append("top-level code of \(file) doesn't run from its first to its last statement line")
            }
        }
        let holdsRoot = { (type: TypeRecord) in
            roots.contains { $0.file == type.file && type.range.contains($0.range) }
        }
        for type in input.types where holdsRoot(type) == false {
            problems.append("type \(type.name) holds no root")
        }
        let lead = RecordGen.module + "::"
        let isTwin = { (record: FunctionRecord) in
            record.key.hasPrefix(lead + RecordGen.keyBefore) || record.key.hasPrefix(lead + RecordGen.keyAfter)
        }
        let records = input.records.filter { isTwin($0) == false }
        let edges = Set(
            records.map { "\($0.file) start \($0.range.start)" } + records.map { "\($0.file) end \($0.range.end)" }
        )
        for twin in input.records where isTwin(twin) && edges.isDisjoint(with: [
            "\(twin.file) start \(twin.range.start)", "\(twin.file) end \(twin.range.end)"
        ]) {
            problems.append("twin \(twin.key) shares no record's start or end")
        }
        let points = Set(input.points)
        for (file, range) in input.records.map({ ($0.file, $0.range) }) + input.types.map({ ($0.file, $0.range) }) {
            for position in [range.start, range.end]
            where points.contains(PlacementCase.Point(file: file, position: position)) == false {
                problems.append("no position at \(file):\(position.line):\(position.column)")
            }
        }
        return problems
    }

    @Test("a draft becomes doubled lines, unique keys, twins beside their records, types and top-level code")
    func layout() {
        let input = PlacementPBT.topLevelCase
        let places = input.records.map { "\($0.key) \(PlacementCase.text(of: $0.range))" }

        #expect(places == [
            "Lib::func run() [0] 2:1-2:13",
            "Lib::func run() [1] 4:1-4:13",
            "Lib::Shelf::func run() @ Sources/Lib/Store.swift [2] 2:1-14:2",
            "Lib::Shelf::func run() @ Sources/Lib/Store.swift / func help() [3] 4:5-4:17",
            "Lib::Shelf::func run() @ Sources/Lib/Store.swift / func help(_: Int) [4] 6:5-12:6",
            "Lib::Shelf::func run() @ Sources/Lib/Store.swift / func help(_: Int) / func deep() [5] 8:9-8:21",
            "Lib::<top-level code> @ Sources/Lib/Shelf.swift 1:1-5:10"
        ])
        #expect(input.types.map { "\($0.name) \($0.file) \(PlacementCase.text(of: $0.range))" } == [
            "Box0 Sources/Lib/Store.swift 1:1-15:1"
        ])
        #expect(Self.problems(of: input).isEmpty)
        #expect(Self.problems(of: PlacementPBT.tiedCase).isEmpty)
        #expect(Self.problems(of: PlacementPBT.testCase).isEmpty)
        #expect(Self.problems(of: PlacementPBT.typeStartCase).isEmpty)
        #expect(Self.problems(of: PlacementPBT.endTwinCase).isEmpty)
    }

    @Test("""
        a longer or shorter twin whose key agrees with its end sorts on its end's side, and a case holds a longer \
        record keyed after the shorter's least key only when its key order says so
        """)
    func agreeingTwins() {
        let input = PlacementCase(draft: PlacementDraft(
            drafts: [PlacementPBT.plainRoot],
            testRoots: 0,
            twins: [
                TwinDraft(record: 0, shape: .longer, isTest: false, keysAgree: true),
                TwinDraft(record: 0, shape: .shorter, isTest: false, keysAgree: true)
            ],
            types: [],
            topLevelFile: 0,
            statements: 0
        ))
        let holdsLongerKeyedAfter = { (input: PlacementCase) in
            RecordGen.placementLabels(of: input).contains(RecordGen.longerKeyedAfter)
        }

        #expect(input.records.map { "\($0.key) \(PlacementCase.text(of: $0.range))" } == [
            "Lib::func run() [0] 2:1-2:13", "Lib::~0 func run() [0] 2:1-2:14", "Lib::!1 func run() [0] 2:1-2:2"
        ])
        #expect(Self.problems(of: input).isEmpty)
        #expect(holdsLongerKeyedAfter(input))
        #expect(holdsLongerKeyedAfter(PlacementPBT.tiedCase) == false)
        #expect(holdsLongerKeyedAfter(PlacementPBT.testCase) == false)
    }

    @Test("every draw is valid: unique keys, statement lines between roots, types around roots, twins at an edge")
    func structure() throws {
        var random = Xoshiro(seed: (5, 6, 7, 8))
        var problems: [String] = []
        for _ in 0..<Self.draws {
            problems += Self.problems(of: try RecordGen.placements.run(using: &random, limit: 1))
        }
        #expect(problems.isEmpty, "\(problems.prefix(3))")
    }

    @Test("the end classes P6.3 tallies, over four hundred draws from a fixed seed")
    func endClasses() throws {
        var random = Xoshiro(seed: (1, 2, 3, 4))
        var counts: [String: Int] = [:]
        for _ in 0..<Self.endDraws {
            let input = try RecordGen.placements.run(using: &random, limit: 1)
            let spans = PlacementPBT.roles.flatMap { roles in
                let placement = PositionPlacement(
                    records: input.records,
                    types: input.types,
                    topLevelLines: input.topLevelLines,
                    fileScopedTypes: [:],
                    roles: roles
                )
                return input.points.flatMap { point in
                    let free = placement.place(at: point.position, end: nil, in: point.file)
                    // The labels read where the position goes with no end, never
                    // the span's own place, so each span is given that place.
                    return PlacementPBT.ends(for: point, free: free, in: input).map { end in
                        PlacementPBT.EndPlace(point: point, roles: roles, free: free, end: end, placed: free)
                    }
                }
            }
            for label in PlacementPBT.endLabels(of: spans, in: input) {
                counts[label, default: 0] += 1
            }
        }
        #expect(counts == [
            PlacementPBT.earlierLineEnd: 385,
            PlacementPBT.laterLineEnd: 400,
            PlacementPBT.pastEnd: 400,
            PlacementPBT.typePastEnd: 306,
            PlacementPBT.withinEnd: 400
        ])
    }

    @Test("the classes of a thousand draws from a fixed seed")
    func classes() throws {
        var random = Xoshiro(seed: (1, 2, 3, 4))
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let order = try RecordGen.placementOrders.run(using: &random, limit: 1)
            for label in PlacementPBT.orderLabels(of: order) {
                counts[label, default: 0] += 1
            }
        }
        #expect(counts == [
            PlacementPBT.reordered: 986,
            PlacementPBT.tieSwapped: 501,
            RecordGen.endTie: 245,
            RecordGen.fileOnly: 1_000,
            RecordGen.longerKeyedAfter: 278,
            RecordGen.offStatement: 244,
            RecordGen.recordTie: 493,
            RecordGen.startTie: 471,
            RecordGen.statementLine: 531,
            RecordGen.testHolder: 905,
            RecordGen.typeOnly: 742,
            RecordGen.typeStartTie: 269,
            RecordGen.typeTie: 538
        ])
    }
}
