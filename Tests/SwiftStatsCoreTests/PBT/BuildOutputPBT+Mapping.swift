//
//  BuildOutputPBT+Mapping.swift
//  SwiftStatsCoreTests
//
//  P1.1's mapping laws: the entries a generated output reads as are mapped
//  onto a measured one-file package, as read (the recordings' root token
//  standing for its root) and moved into its file at their line and column
//  taken modulo its size, so placement, sums and rounding run on its
//  records, and every time is accounted for: each kind's entries counted,
//  the synthesized ones with their time, none dropped, and the totals
//  adding each placed function-body time once, rounded half up, and
//  each record, type and file showing the time the totals count on it;
//  and each entry as read dropped where its path lies, worked out from the
//  path alone: under the root in a file the package doesn't hold as
//  unscanned, elsewhere as outside the root.
//

@testable import SwiftStatsCore
import Testing

/// P1.1's package and mapping laws.
extension BuildOutputPBT {
    /// Entries and what a timing mapper made of them.
    struct MappedEntries {
        /// The entries mapped.
        let entries: [TimingEntry]
        /// What mapping them gave.
        let mapped: TimingMapper.Mapped
    }

    /// Where the entries of `entries` with a place lie, as read with the
    /// recordings' root token standing for the package's root.
    struct AsReadPlaces {
        /// Those in a macro expansion's buffer: their file name, after the
        /// last slash, starts with `@__swiftmacro_`.
        let macro: [TimingEntry]
        /// The others under the root, in a file other than the package's.
        let unscanned: [TimingEntry]
        /// The others not under the root.
        let outside: [TimingEntry]
    }

    /// Hundredths of a millisecond in one.
    static let hundredthsPerMillisecond = 100
    /// Half a millisecond in hundredths, where rounding goes up.
    static let halfMillisecond = 50
    /// The file of the package P1.1 maps entries onto.
    static let libraryFile = "Sources/Lib/Lib.swift"
    /// The package's one file: top-level functions and a type with a
    /// stored property and a method, and no function declared in a body,
    /// so the totals count every function-body entry placed in it.
    static let librarySource = """
        public func first() -> Int { 1 }
        public struct Box {
            public var stored = 1
            public func doubled() -> Int {
                stored * 2
            }
        }
        public func last() -> Int {
            first() + Box().doubled()
        }

        """
    /// The lines an entry moved into the package's file lands on, taken
    /// modulo: line 0, each of its nine lines, and one past its end.
    static let movedLines = 11
    /// The columns an entry moved into the file lands on, taken modulo:
    /// column 0 to two past its longest line's last.
    static let movedColumns = 37
    /// What P1.1's tally counts when the moved entries reach a record.
    static let onRecord = "an entry on a record"
    /// What P1.1's tally counts when they reach a type or the file.
    static let onAttachment = "an entry on a type or the file"
    /// What P1.1's tally counts when an entry has no place.
    static let onNothing = "a synthesized entry"
    /// The placements the mapping laws quantify over, each of which P1.1
    /// must reach at least once (design D14: refused only when one never
    /// fires). The generator's meta-test counts them in 403 (a record), 480
    /// (a type or the file) and 213 (a synthesized entry) of 1,000 outputs,
    /// so `(1 - 0.213)^100`, about 4 * 10^-11, is the most a run of 100
    /// misses one.
    static let placements = [onRecord, onAttachment, onNothing]
    /// What P1.1's tally counts when an entry as read lies under the root,
    /// in a file the package doesn't hold.
    static let asReadUnscanned = "an entry as read under the root, in a file the package doesn't hold"
    /// What P1.1's tally counts when an entry as read lies outside the root.
    static let asReadOutside = "an entry as read outside the root"
    /// The places of the entries as read that the as-read law judges, each
    /// of which P1.1 must reach at least once (design D14: the generator's
    /// meta-test counts them in 233 (under the root) and 577 (outside it)
    /// of 1,000 outputs, so `(1 - 0.233)^100`, about 3 * 10^-12, is the
    /// most a run of 100 misses one).
    static let asReadPlaces = [asReadUnscanned, asReadOutside]

    /// Whether mapping `given.entries` gave what it must for any entries:
    /// the totals count each kind's entries, and the synthesized entries
    /// (no place) are counted with their time summed and rounded to whole
    /// milliseconds once, half up. Records an issue for each law that
    /// fails.
    static func checkMapping(_ given: MappedEntries, subject: String) -> Bool {
        let synthesized = given.entries.filter { $0.place == nil }
        let synthesizedCount = BuildEntryCount(
            entries: synthesized.count,
            milliseconds: halfUpMilliseconds(synthesized.map(\.hundredths))
        )
        let totals = given.mapped.totals
        return holds(
            [
                (totals.functionEntries == given.entries.count { $0.kind == .function }, "counts every function entry"),
                (totals.expressionEntries == given.entries.count { $0.kind == .expression }, "counts every expression"),
                (given.mapped.unmapped.synthesized == synthesizedCount, "counts the synthesized entries and their time")
            ],
            subject: subject
        )
    }

    /// `entries`' entries with a place, as read with the recordings' root
    /// token standing for `root`, by where their paths lie, worked out from
    /// the paths alone, apart from `SourcePaths`, in `TimingMapper`'s order:
    /// in a macro buffer; else under `root` in a file other than the
    /// package's; else not under `root`. An entry on the package's file is
    /// in none.
    static func asReadPlaces(_ entries: [TimingEntry], root: String) -> AsReadPlaces {
        let prefix = root + "/"
        let paths = entries.compactMap { entry in entry.place.map { (path: $0.path, entry: entry) } }
        let isMacro = { (path: String) in
            (path.split(separator: "/").last.map(String.init) ?? path).hasPrefix(TimingMapper.macroBufferPrefix)
        }
        let file = paths.filter { isMacro($0.path) == false }
        return AsReadPlaces(
            macro: paths.filter { isMacro($0.path) }.map(\.entry),
            unscanned: file.filter { $0.path.hasPrefix(prefix) && $0.path != prefix + libraryFile }.map(\.entry),
            outside: file.filter { $0.path.hasPrefix(prefix) == false }.map(\.entry)
        )
    }

    /// Whether mapping `given.entries`, as read with the recordings' root
    /// token standing for `root`, dropped each entry with a place where its
    /// path lies (`TimingMapper`'s header: `outsideRoot`, then `unscanned`,
    /// "in the root, a file the scan didn't parse"; `SourcePaths`'
    /// `packagePath(of:in:)`: "relative to the root ...; nil when it lies
    /// outside the root"): one under the root in a file the package doesn't
    /// hold as unscanned, any other not under it as outside the root, each
    /// class counted with its entries' time, both kinds, summed and rounded
    /// to whole milliseconds once, half up; those in a macro buffer left in
    /// it, counted so (`TimingMapper` classes `macro` first); and none as
    /// built or changed. Records an issue for each law that fails.
    static func checkAsRead(_ given: MappedEntries, root: String, subject: String) -> Bool {
        let places = asReadPlaces(given.entries, root: root)
        let count = { (entries: [TimingEntry]) in
            BuildEntryCount(entries: entries.count, milliseconds: halfUpMilliseconds(entries.map(\.hundredths)))
        }
        let none = BuildEntryCount(entries: 0, milliseconds: 0)
        let dropped = given.mapped.dropped
        return holds(
            [
                (
                    dropped.unscanned == count(places.unscanned),
                    "drops each entry under the root in a file the package doesn't hold as unscanned, with its time"
                ),
                (
                    dropped.outsideRoot == count(places.outside),
                    "drops each entry not under the root as outside it, with its time"
                ),
                (given.mapped.unmapped.macro == count(places.macro), "leaves each entry in a macro buffer there"),
                ([dropped.build, dropped.fileChanged].allSatisfy { $0 == none }, "drops no entry as built or changed")
            ],
            subject: subject
        )
    }

    /// `mapped` with its entries dropped as unscanned dropped as outside
    /// the root instead: what a mapper that makes no path relative to the
    /// root gives (SourcePaths 148:76, 149:20), a planted defect.
    static func unscannedAsOutside(_ mapped: TimingMapper.Mapped) -> TimingMapper.Mapped {
        let dropped = mapped.dropped
        let outside = BuildEntryCount(
            entries: dropped.outsideRoot.entries + dropped.unscanned.entries,
            milliseconds: dropped.outsideRoot.milliseconds + dropped.unscanned.milliseconds
        )
        return TimingMapper.Mapped(
            records: mapped.records,
            attachments: mapped.attachments,
            unmapped: mapped.unmapped,
            dropped: BuildDropped(
                build: dropped.build,
                outsideRoot: outside,
                fileChanged: dropped.fileChanged,
                unscanned: BuildEntryCount(entries: 0, milliseconds: 0)
            ),
            totals: mapped.totals,
            counted: mapped.counted
        )
    }

    /// Whether mapping `given.entries`, all of them in the package's file
    /// or synthesized, placed every entry with a place: none dropped or in
    /// a macro buffer, the totals adding each placed function-body entry's
    /// time exactly once (no record in the file is nested in a body),
    /// rounded half up, and each record, type and file the totals count
    /// showing its counted time, rounded half up, in its own figures
    /// (`records` and `attachments`). Records an issue for each law that
    /// fails.
    static func checkPlaced(_ given: MappedEntries, subject: String) -> Bool {
        let placed = given.entries.filter { $0.place != nil && $0.kind == .function }.map(\.hundredths)
        let none = BuildEntryCount(entries: 0, milliseconds: 0)
        let dropped = given.mapped.dropped
        let left = [dropped.build, dropped.outsideRoot, dropped.fileChanged, dropped.unscanned]
        let shown = shownTimes(given.mapped)
        let counted = given.mapped.counted.mapValues { halfUpMilliseconds([$0]) }
        return holds(
            [
                (left.allSatisfy { $0 == none }, "drops no entry"),
                (given.mapped.unmapped.macro == none, "leaves no entry in a macro buffer"),
                (given.mapped.counted.values.reduce(0, +) == placed.reduce(0, +), "counts each placed time once"),
                (given.mapped.totals.milliseconds == halfUpMilliseconds(placed), "totals the placed functions' time"),
                (
                    shown.count == counted.count && Dictionary(shown) { first, _ in first } == counted,
                    "shows each counted time on its record, type or file"
                )
            ],
            subject: subject
        )
    }

    /// The function-body time `mapped` shows on each record, type and
    /// file, in whole milliseconds, by placement: one pair for each figure
    /// in `records` and `attachments` that holds a time. With nothing
    /// nested in a body, these are exactly the placements `counted` holds.
    static func shownTimes(_ mapped: TimingMapper.Mapped) -> [(TimingMapper.Placement, Int)] {
        let onRecords = mapped.records.compactMap { record in
            record.milliseconds.map { (TimingMapper.Placement.record(record.key), $0) }
        }
        let onAttachments = mapped.attachments.compactMap { attachment in
            attachment.milliseconds.map { milliseconds in
                let placement: TimingMapper.Placement = attachment.attachedTo == .type
                    ? .type(attachment.owner)
                    : .file(attachment.owner)
                return (placement, milliseconds)
            }
        }
        return onRecords + onAttachments
    }

    /// Counts in `tally` each place of `entries`, as read with the
    /// recordings' root token standing for `root`, that the as-read law
    /// judges: under the root in a file the package doesn't hold, and
    /// outside the root.
    static func tallyAsRead(_ entries: [TimingEntry], root: String, in tally: AntecedentTally) {
        let places = asReadPlaces(entries, root: root)
        if places.unscanned.isEmpty == false {
            tally.fire(asReadUnscanned)
        }
        if places.outside.isEmpty == false {
            tally.fire(asReadOutside)
        }
    }

    /// Counts in `tally` each placement `mapped` reached: a record, a type
    /// or the file, and none.
    static func tally(_ mapped: TimingMapper.Mapped, in tally: AntecedentTally) {
        if mapped.records.isEmpty == false {
            tally.fire(onRecord)
        }
        if mapped.attachments.isEmpty == false {
            tally.fire(onAttachment)
        }
        if mapped.unmapped.synthesized.entries > 0 {
            tally.fire(onNothing)
        }
    }

    /// The sum of `hundredths` in whole milliseconds, half up. Sums of
    /// generated times stay far below what an `Int` holds: at most 40
    /// lines of under 10^14 hundredths each.
    static func halfUpMilliseconds(_ hundredths: [Int]) -> Int {
        (hundredths.reduce(0, +) + halfMillisecond) / hundredthsPerMillisecond
    }

    /// `entries` with each place's recordings' root token (`@ROOT@`)
    /// replaced by `root`.
    static func rooted(_ entries: [TimingEntry], at root: String) -> [TimingEntry] {
        entries.map { entry in
            guard let place = entry.place, place.path.hasPrefix(BuildOutputGen.recordedRoot) else {
                return entry
            }
            let path = root + place.path.dropFirst(BuildOutputGen.recordedRoot.count)
            return TimingEntry(
                kind: entry.kind,
                hundredths: entry.hundredths,
                place: BuildPlace(path: path, line: place.line, column: place.column),
                declaration: entry.declaration
            )
        }
    }

    /// `entries` with each place moved into the package's file under
    /// `root`, its line and column taken modulo `movedLines` and
    /// `movedColumns`, so they land before, on and past its records.
    static func moved(_ entries: [TimingEntry], into root: String) -> [TimingEntry] {
        entries.map { entry in
            guard let place = entry.place else {
                return entry
            }
            return TimingEntry(
                kind: entry.kind,
                hundredths: entry.hundredths,
                place: BuildPlace(
                    path: root + "/" + libraryFile,
                    line: place.line % movedLines,
                    column: place.column % movedColumns
                ),
                declaration: entry.declaration
            )
        }
    }

    /// The package P1.1 maps entries onto, measured; nil, with an issue
    /// recorded, when a record in it is nested in a body, which the
    /// totals law assumes none is.
    static func library() throws -> TimingFigureTests.Library? {
        let library = try TimingFigureTests.Library(TemporaryPackage([libraryFile: librarySource]))
        guard TimingMapper.nestedInBody(library.measured.records, types: library.measured.types).isEmpty else {
            Issue.record("a record of P1.1's package is nested in a body")
            library.package.remove()
            return nil
        }
        return library
    }
}
