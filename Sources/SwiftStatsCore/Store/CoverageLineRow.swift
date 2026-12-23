//
//  CoverageLineRow.swift
//  SwiftStatsCore
//
//  The `coverageLine` table (store v4, M5): one row per kept file of a
//  snapshot holding coverage, with its line data as text. `lines` holds
//  runs `start-end:count`, a `*` after the count marking partly run lines,
//  and `skipped` ranges `start-end`, each comma-separated, in order.
//  Counts are the 64-bit counts the export gives, saturated ones included.
//  Store v9 adds `markers`, the crash markers
//  `rule:line:unrun:uncounted:unsure:total`, and whether the file is
//  generated.
//

import GRDB

/// One kept file's line data in a snapshot.
struct CoverageLineRow: Codable, FetchableRecord, PersistableRecord {
    /// The table name.
    static let databaseTableName = "coverageLine"
    /// Separates runs, and ranges.
    private static let separator: Character = ","
    /// Separates a range's ends.
    private static let rangeSeparator: Character = "-"
    /// Separates a run's range from its count.
    private static let countSeparator: Character = ":"
    /// Marks a partly run run.
    private static let partlyRunMark: Character = "*"
    /// The parts of a range (its ends) and of a run (range and count).
    private static let pairCount = 2

    /// The snapshot.
    var snapshotId: Int64
    /// The file, relative to the package root.
    var file: String
    /// Its runs.
    var lines: String
    /// Its skipped ranges.
    var skipped: String
    /// Its marker lines; empty in rows written before v9.
    var markers: String
    /// Whether it is generated; false in rows written before v9.
    var generated: Bool

    /// The row for `file` in snapshot `snapshotId`.
    init(_ file: CoverageFileLines, snapshotId: Int64) {
        self.snapshotId = snapshotId
        self.file = file.file
        lines = file.lines.map { run in
            "\(run.start)\(Self.rangeSeparator)\(run.end)\(Self.countSeparator)\(run.count)"
                + (run.partlyRun ? String(Self.partlyRunMark) : "")
        }
        .joined(separator: String(Self.separator))
        skipped = file.skipped.map { "\($0.start)\(Self.rangeSeparator)\($0.end)" }
            .joined(separator: String(Self.separator))
        markers = file.markers.map { marker in
            let numbers = [marker.line, marker.unrun, marker.uncounted, marker.unsure, marker.total]
            return ([marker.rule] + numbers.map(String.init)).joined(separator: String(Self.countSeparator))
        }
        .joined(separator: String(Self.separator))
        generated = file.generated
    }

    /// The range `text` writes as `start-end`; nil when it doesn't.
    private static func range(_ text: Substring) -> CoverageLineRange? {
        let ends = text.split(separator: rangeSeparator, omittingEmptySubsequences: false)
        guard ends.count == pairCount, let start = Int(ends[0]), let end = Int(ends[1]) else {
            return nil
        }
        return CoverageLineRange(start: start, end: end)
    }

    /// The run `text` writes as `start-end:count`, with `*` when partly
    /// run; nil when it doesn't.
    private static func run(_ text: Substring) -> CoverageLineRun? {
        let partlyRun = text.last == partlyRunMark
        let parts = text.dropLast(partlyRun ? 1 : 0).split(separator: countSeparator, omittingEmptySubsequences: false)
        guard parts.count == pairCount, let range = range(parts[0]), let count = Int64(parts[1]) else {
            return nil
        }
        return CoverageLineRun(start: range.start, end: range.end, count: count, partlyRun: partlyRun)
    }

    /// The marker line `text` writes as 
    /// `rule:line:unrun:uncounted:unsure:total`; nil when it doesn't.
    private static func marker(_ text: Substring) -> CoverageMarkerLine? {
        var parts = text.split(separator: countSeparator, omittingEmptySubsequences: false).makeIterator()
        guard let rule = parts.next(),
              let line = parts.next().flatMap({ Int($0) }),
              let unrun = parts.next().flatMap({ Int($0) }),
              let uncounted = parts.next().flatMap({ Int($0) }),
              let unsure = parts.next().flatMap({ Int($0) }),
              let total = parts.next().flatMap({ Int($0) }),
              parts.next() == nil else {
            return nil
        }
        return CoverageMarkerLine(
            line: line,
            rule: String(rule),
            unrun: unrun,
            uncounted: uncounted,
            unsure: unsure,
            total: total
        )
    }

    /// The file's line data this row records; it throws when the text is
    /// damaged.
    func fileLines() throws -> CoverageFileLines {
        let runs = lines.split(separator: Self.separator).map(Self.run)
        let ranges = skipped.split(separator: Self.separator).map(Self.range)
        let marked = markers.split(separator: Self.separator).map(Self.marker)
        guard runs.allSatisfy({ $0 != nil }), ranges.allSatisfy({ $0 != nil }), marked.allSatisfy({ $0 != nil }) else {
            throw StoreError.corruptReport("the coverage line data of \(file)")
        }
        return CoverageFileLines(
            file: file,
            lines: runs.compactMap(\.self),
            skipped: ranges.compactMap(\.self),
            markers: marked.compactMap(\.self),
            generated: generated
        )
    }
}
