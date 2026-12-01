//
//  RecordGen+Placement.swift
//  SwiftStatsCoreTests
//
//  Placement cases for P6.1 to P6.4 (design §3, §4.3): `RecordGen`'s roots,
//  with test roots, twins beside records (equal ranges, shared starts with
//  keys against or with their ends, and shared ends), types around roots
//  or over a file, and top-level code on chosen free lines, built by
//  `PlacementCase`. Every decision shrinks toward fewer, plainer records:
//  no test root, no twin (and a twin's key against its end), no type, no
//  top-level code.
//  The classes a case falls in are read from the case alone (its records,
//  types and statement lines), never from a placement, so a placement
//  defect can't hide the cases that show it.
//

import PropertyBased
@testable import SwiftStatsCore

/// Placement cases.
extension RecordGen {
    /// How many twins a case draws (assumed: enough for two ties in one
    /// case, a shrink stays short, design D7).
    static let twinCount = 0...3
    /// How many types a case draws (assumed, as `twinCount`).
    static let typeCount = 0...3
    /// The largest record index a twin draws, taken modulo the record
    /// count (forced: the most records `RecordGen`'s roots build, five
    /// roots of ten records each, less one).
    static let largestRecordPick = 49
    /// The free lines whose statement bits a case draws (assumed: enough
    /// for statements before, between and after a file's roots).
    static let statementBits = 8
    /// The order keys drawn (assumed: record `i` and type `i` take key
    /// `i` modulo the count, ties by index, so any order of sixteen is
    /// reachable and a shrink stays short, as `TargetOrderGen`'s).
    static let orderKeyCount = 16
    /// The largest order key drawn: one below the count.
    static let largestOrderKey = orderKeyCount - 1
    /// What every generated line number is multiplied by, so an odd line
    /// lies between any two lines that held records and none starts there.
    static let lineSpacing = 2
    /// The column a type around a root starts at, on the line above the
    /// root: past column 1, where the type around the root before it ends,
    /// so the two don't meet.
    static let typeColumn = 2
    /// The columns a top-level statement line runs to.
    static let statementWidth = 10
    /// The mark after `Lib::` in a twin's key that sorts it before every
    /// generated key (`!` is below every letter).
    static let keyBefore = "!"
    /// The mark that sorts it after every generated key (`~` is above
    /// every letter).
    static let keyAfter = "~"

    /// What the meta-test and the tallies count when records of one range
    /// hold a position: the key tie-break decides.
    static let recordTie = "records of one range"
    /// What they count when records share a start and end apart: the end
    /// tie-break decides.
    static let startTie = "records sharing a start"
    /// What they count when records share an end and start apart: the
    /// start tie-break decides.
    static let endTie = "records sharing an end"
    /// What they count when a record's range is held by a longer record
    /// sharing its start whose key sorts after the least key of that
    /// range: in key order a longer holder follows the innermost, so an end
    /// tie-break that moves to any other end names it (CloneMapper 154:38).
    static let longerKeyedAfter = "a longer record sharing a start, keyed after the least key of the shorter's range"
    /// What they count when there is top-level code.
    static let statementLine = "top-level code"
    /// What they count when top-level code's range holds a line that is no
    /// statement line of it.
    static let offStatement = "a line of top-level code's range off its statements"
    /// What they count when only a type holds some position.
    static let typeOnly = "a position only a type holds"
    /// What they count when types of one range hold a position.
    static let typeTie = "types of one range"
    /// What they count when types sharing a start and ending apart hold a
    /// position no record holds: the type end tie-break decides.
    static let typeStartTie = "types sharing a start, holding a position no record holds"
    /// What they count when a record other than production code holds a
    /// position.
    static let testHolder = "a test or helper record holding a position"
    /// What they count when nothing holds some position: always, since
    /// line 0 is placed.
    static let fileOnly = "a position nothing holds"

    /// A twin beside a record; a `longer` or `shorter` one's key agrees
    /// with its end half the time.
    static let twinDrafts = zip(
        Gen<Int>.value(in: 0...largestRecordPick),
        Gen<Int>.value(in: TwinDraft.Shape.allCases.indices),
        flag,
        flag
    )
    .map { record, shape, isTest, keysAgree in
        TwinDraft(record: record, shape: TwinDraft.Shape.allCases[shape], isTest: isTest, keysAgree: keysAgree)
    }

    /// A type drawn for a root.
    static let typeDrafts = zip(
        Gen<Int>.value(in: 0...(rootCount.upperBound - 1)),
        Gen<Int>.value(in: TypeDraft.Shape.allCases.indices)
    )
    .map { root, shape in
        TypeDraft(root: root, shape: TypeDraft.Shape.allCases[shape])
    }

    /// Placement cases.
    static let placements = zip(
        roots.array(of: rootCount),
        Gen<Int>.value(in: 0...((1 << rootCount.upperBound) - 1)),
        twinDrafts.array(of: twinCount),
        typeDrafts.array(of: typeCount),
        Gen<Int>.value(in: 0...files.count),
        Gen<Int>.value(in: 0...((1 << statementBits) - 1))
    )
    .map { drafts, testRoots, twins, types, topLevelFile, statements in
        PlacementCase(draft: PlacementDraft(
            drafts: drafts,
            testRoots: testRoots,
            twins: twins,
            types: types,
            topLevelFile: topLevelFile,
            statements: statements
        ))
    }

    /// A placement case listed in a drawn order.
    static let placementOrders = zip(
        placements,
        Gen<Int>.value(in: 0...largestOrderKey).array(of: orderKeyCount...orderKeyCount)
    )
    .map(PlacementOrder.init(input:keys:))

    /// The classes `input` falls in, for the meta-test and the tallies. A
    /// type holds a position alone at one of its own boundaries if
    /// anywhere it does (its start sits on a free line above its root, its
    /// end on one below), and every record holds its own start, so only
    /// those positions and line 0 are looked at.
    static func placementLabels(of input: PlacementCase) -> [String] {
        let records = input.records
        let typeRanges = input.types.map { "\($0.file) \(PlacementCase.text(of: $0.range))" }
        let typeEdges = input.points.filter { point in
            input.types.contains { type in
                type.file == point.file && (type.range.start == point.position || type.range.end == point.position)
            }
        }
        let classes = [
            (hasTie(records.map { "\($0.file) \(PlacementCase.text(of: $0.range))" }), recordTie),
            (Dictionary(grouping: records) { "\($0.file) \($0.range.start.line):\($0.range.start.column)" }
                .values.contains { Set($0.map(\.range.end)).count > 1 }, startTie),
            (Dictionary(grouping: records) { "\($0.file) \($0.range.end.line):\($0.range.end.column)" }
                .values.contains { Set($0.map(\.range.start)).count > 1 }, endTie),
            (Dictionary(grouping: records) { "\($0.file) \($0.range.start.line):\($0.range.start.column)" }
                .values.contains(where: hasLongerKeyedAfter), longerKeyedAfter),
            (input.topLevelLines.isEmpty == false, statementLine),
            (records.contains { record in
                guard record.kind == .topLevelCode else {
                    return false
                }
                let statements = input.topLevelLines[record.file] ?? []
                return (record.range.start.line...record.range.end.line).contains { statements.contains($0) == false }
            }, offStatement),
            (typeEdges.contains { input.holders(of: $0, roles: .every).isEmpty }, typeOnly),
            (hasTie(typeRanges), typeTie),
            (typeEdges.contains { point in
                input.holders(of: point, roles: .every).isEmpty
                    && Dictionary(grouping: input.typesHolding(point)) { $0.range.start }
                        .values.contains { Set($0.map(\.range.end)).count > 1 }
            }, typeStartTie),
            (records.contains { $0.role != .production }, testHolder),
            (input.points.contains { point in
                point.position.line == 0 && input.holders(of: point, roles: .every).isEmpty
                    && input.typesHolding(point).isEmpty
            }, fileOnly)
        ]
        return classes.filter(\.0).map(\.1).sorted()
    }

    /// Whether, among `sharing`, records of one file sharing a start, one
    /// longer than another has a key after the least key of that other's
    /// range. Ends are compared as (line, column) pairs, not by
    /// `SourcePosition`'s order (design D12).
    static func hasLongerKeyedAfter(_ sharing: [FunctionRecord]) -> Bool {
        guard sharing.count > 1 else {
            return false
        }
        let end = { (record: FunctionRecord) in (record.range.end.line, record.range.end.column) }
        return sharing.contains { shorter in
            let least = sharing.filter { end($0) == end(shorter) }.map(\.key).min() ?? shorter.key
            return sharing.contains { end($0) > end(shorter) && $0.key > least }
        }
    }

    /// Whether some text of `texts` repeats.
    static func hasTie(_ texts: [String]) -> Bool {
        Set(texts).count < texts.count
    }
}
