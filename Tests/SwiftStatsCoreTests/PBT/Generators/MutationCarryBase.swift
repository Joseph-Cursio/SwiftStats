//
//  MutationCarryBase.swift
//  SwiftStatsCoreTests
//
//  The held snapshot and the rescan the mutation carry model perturbs
//  (design §5.1), from the recorded samples the mutation carry tests use:
//  the Coverage fixture scanned once (`MutationCarrySamples`), held with
//  its recorded SwiftMutator run mapped as a scan maps it and collected by
//  the hand-made run (mapped by this build's rule), with a mapping warning
//  and a warning of another kind, and rescanned a day later by a plain
//  scan at the same commit `c1`, on a clean tree or over the same
//  uncommitted changes. Five mutants join the recorded ones, as
//  `MutationFileClassTests` makes them: two attached to files both scans
//  list, `Café.swift`, which the mutant spells decomposed and the scans
//  precomposed (one path in NFC), and `Caff.swift`, which sorts before it
//  in NFC and after it by the decomposed bytes, so a files check in NFC
//  order can be told from one in byte order; one placed in a type,
//  `Limits`, in `Limits.swift`, a file both scans list that holds no other
//  mapped mutant (the recorded run's one type-placed mutant shares
//  `Accessors.swift` with mutants placed in records), so the files check
//  can be seen to compare a file for its type-placed mutants; and one
//  unmapped as not parsed in `Latin1.swift`, which the scans don't parse,
//  beside the recorded one unmapped as excluded in `Excluded.swift`; and
//  one unmapped as its file changed in `Unlinked.swift`, a file both scans
//  parse that holds no mapped mutant, so a mutant unmapped for a reason
//  other than its file being excluded or not parsed can be seen to refuse
//  nothing (`MutationCarry`'s header refuses only for a mutant "left
//  unmapped because its file wasn't parsed"). The held results are what
//  the store reads back for a rescan (`HeldMutation`'s header): where the
//  snapshot stood in git, its swiftmutator run, the results as its rows
//  give them back, the warnings describing them, and the span of each of
//  its production records (`hold`). A base carries: nothing it compares
//  differs.
//

import Foundation
@testable import SwiftStatsCore

/// A held snapshot with mutation results and a rescan of the same tree.
struct MutationCarryBase: Sendable {
    /// The tree both scans saw: a clean tree at `c1`, or uncommitted
    /// changes at `c1` hashed `aaa`, as for the coverage carry.
    typealias Tree = CoverageCarryBase.Tree

    /// H's results as a set of held-side commands leaves them, and what
    /// they say the carry compares.
    struct Left: Sendable {
        /// The results, their records and counts worked out from the
        /// mutants left.
        let results: StoredMutation
        /// What the mutants left say the carry compares.
        let view: HeldView
    }

    /// What a set of held mutants says the carry compares, as
    /// `MutationCarry`'s header says it: the keys of the records a mutant
    /// names (placed in a record), the paths of the files holding mapped
    /// mutants (placed in a record, a type or the file), and the paths of
    /// the files holding mutants unmapped because their file was excluded
    /// or not parsed. Paths are `String`s, whose equality and hashing are
    /// canonical, so a path matches its NFC spelling.
    struct HeldView: Sendable {
        /// The keys a mutant names.
        let named: Set<String>
        /// The paths of files holding mapped mutants.
        let mapped: Set<String>
        /// The paths of files holding unparsed mutants.
        let unparsed: Set<String>

        /// The view of `mutants`.
        init(_ mutants: [Mutant]) {
            let reasons = [PackageFileClassifier.excludedReason, PackageFileClassifier.notParsedReason]
            named = Set(mutants.filter { $0.place == .record }.compactMap(\.owner))
            mapped = Set(mutants.filter { [.record, .type, .file].contains($0.place) }.map(\.path))
            unparsed = Set(
                mutants.filter { $0.place == .unmapped && $0.reason.map(reasons.contains) == true }.map(\.path)
            )
        }
    }

    /// Why the bases couldn't be built.
    enum Failure: Error {
        /// The held snapshot held no results to read back.
        case nothingHeld
        /// The recorded run holds no mutant attached to its file, none
        /// placed in a type, or none unmapped.
        case noTemplate
    }

    /// `Café.swift` as its mutant spells it: `e` and a combining acute
    /// accent.
    static let decomposed = "Sources/Probe/Cafe\u{301}.swift"
    /// `Café.swift` as the scans spell it, in NFC.
    static let precomposed = "Sources/Probe/Caf\u{E9}.swift"
    /// `Caff.swift`: before `Café.swift` in NFC, after it by the
    /// decomposed bytes.
    static let caff = "Sources/Probe/Caff.swift"
    /// A file the scans don't parse, not being UTF-8, holding a mutant
    /// unmapped as not parsed.
    static let latin1 = "Sources/Probe/Latin1.swift"
    /// A file both scans list whose one mutant is placed in its type.
    static let typed = "Sources/Probe/Limits.swift"
    /// The type `typed`'s mutant is placed in.
    static let typedOwner = "Probe::Limits"
    /// A mapping warning, which describes the results, so the store reads
    /// it back with them.
    static let mappingWarning = MutationSession.warning(
        "\(caff), Sources/Probe/caff.swift differ only in case or Unicode normalisation, which some volumes can't "
            + "tell apart, so their mutants may be mapped to the wrong one"
    )
    /// A warning of a kind that doesn't describe mutation results, which
    /// the held snapshot's report holds and the store doesn't read back
    /// with them.
    static let otherWarning = ScanWarning(
        file: "Sources/Probe/Counter.swift",
        message: "a warning of another collector"
    )
    /// The bases, built once from one scan of the Coverage fixture.
    static let built = Result { try build() }

    /// The tree both scans saw.
    let tree: Tree
    /// The snapshot a `scan --mutation` stored: the scan, its results and
    /// SwiftMutator run, and both warnings.
    let heldSnapshot: ScannedSnapshot
    /// Its results as the store reads them back for a rescan.
    let held: HeldMutation
    /// The rescan, a day later, whose SwiftMutator run wasn't asked for.
    let scan: ScannedSnapshot
    /// H's results and what they say the carry compares, as each set of
    /// held-side commands leaves them, by the set.
    let left: [Set<CarryGen.MutationPerturbation>: Left]

    /// The bases, one per tree, in `Tree`'s order.
    static func all() throws -> [Self] {
        try built.get()
    }

    /// The results `snapshot` holds as the store reads them back for a
    /// rescan (`HeldMutation`'s header): its git state, its swiftmutator
    /// run, its results, the warnings among its report's that describe
    /// them, and its production records' spans; nil when its SwiftMutator
    /// run didn't run or it holds no results. The rows hold the results
    /// whole and a scan builds its results through them (`MutationRows`'
    /// header), so results that came from the rows, as every report here
    /// did, read back as themselves; the store walk checks it.
    static func hold(_ snapshot: ScannedSnapshot) -> HeldMutation? {
        let run = snapshot.info.collectors.first { $0.name == MutationAdapter.name }
        guard let run, run.state == .ran, let mutation = snapshot.report.mutation else {
            return nil
        }
        let spans = snapshot.report.records.filter { $0.role == .production }.map { record in
            (
                record.key,
                HeldMutation.Span(file: record.file, startLine: record.range.start.line, endLine: record.range.end.line)
            )
        }
        return HeldMutation(
            git: snapshot.info.git,
            run: run,
            results: StoredMutation(report: mutation),
            warnings: snapshot.report.warnings.filter(MutationSession.describesResults),
            spans: Dictionary(spans) { first, _ in first }
        )
    }

    /// Whether `left` and `right` hold the same git state, run, results,
    /// warnings and spans.
    static func same(_ left: HeldMutation, _ right: HeldMutation) -> Bool {
        left.git == right.git && left.run == right.run && left.results == right.results
            && left.warnings == right.warnings && left.spans == right.spans
    }

    /// One base per tree, from one scan of the Coverage fixture.
    private static func build() throws -> [Self] {
        let scanned = try MutationCarrySamples.scan(git: MutationCarrySamples.clean)
        let recorded = try MutationCarrySamples.results()
        guard let template = recorded.mutants.first(where: { $0.place == .file }),
              let typeTemplate = recorded.mutants.first(where: { $0.place == .type }),
              let excluded = recorded.mutants.first(where: { $0.place == .unmapped }) else {
            throw Failure.noTemplate
        }
        let spelled = [(decomposed, precomposed), (caff, caff)]
        let listed = spelled.map { _, path in path } + [typed]
        let files = scanned.report.files + listed.map { path in
            FileRecord(
                path: path,
                module: "Probe",
                lines: 1,
                strippedLines: 1,
                generated: false,
                sha256: hash(of: path)
            )
        }
        let report = CarryRecords.report(
            scanned.report,
            records: scanned.report.records,
            types: scanned.report.types,
            files: files.sorted { $0.path < $1.path }
        )
        let attached = try spelled.map { path, owner in
            var row = MutantRow(template, ordinal: 0, snapshotId: 0)
            (row.path, row.owner, row.fileSHA256) = (path, owner, hash(of: owner))
            return try row.mutant
        }
        var inType = MutantRow(typeTemplate, ordinal: 0, snapshotId: 0)
        (inType.path, inType.owner, inType.fileSHA256) = (typed, typedOwner, hash(of: typed))
        var unparsed = MutantRow(excluded, ordinal: 0, snapshotId: 0)
        (unparsed.path, unparsed.reason) = (latin1, PackageFileClassifier.notParsedReason)
        unparsed.fileSHA256 = hash(of: latin1)
        var changed = MutantRow(excluded, ordinal: 0, snapshotId: 0)
        (changed.path, changed.reason) = (CarryGen.unlinkedFile, MutationMapper.fileChanged)
        changed.fileSHA256 = hash(of: latin1)
        let added = attached + [try inType.mutant, try unparsed.mutant, try changed.mutant]
        let results = MutationRows.normalized(Self.results(recorded, mutants: recorded.mutants + added))
        let plain = ScannedSnapshot(info: scanned.info, report: report)
        return try Tree.allCases.map { tree in
            try base(of: tree, plain: plain, results: results)
        }
    }

    /// The base of `tree`: `plain` held with `results` and both warnings,
    /// and rescanned a day later.
    private static func base(of tree: Tree, plain: ScannedSnapshot, results: MutationReport) throws -> Self {
        let state = CoverageCarryBase.git(of: tree)
        let replaced = MutationSnapshots.replacing(plain, git: state, mutation: results, run: MutationCarrySamples.run)
        let stored = ScannedSnapshot(
            info: replaced.info,
            report: replaced.report.with(warnings: [mappingWarning, otherWarning])
        )
        guard let heldResults = hold(stored) else {
            throw Failure.nothingHeld
        }
        let info = SnapshotInfo(
            package: plain.info.package,
            git: state,
            date: SnapshotScanner.format(MutationCarrySamples.later(1)),
            toolchain: plain.info.toolchain,
            collectors: plain.info.collectors
        )
        return Self(
            tree: tree,
            heldSnapshot: stored,
            held: heldResults,
            scan: ScannedSnapshot(info: info, report: plain.report),
            left: leftovers(of: heldResults.results)
        )
    }

    /// `results` as each set of held-side commands leaves them, by the
    /// set, the empty set leaving them whole.
    private static func leftovers(of results: StoredMutation) -> [Set<CarryGen.MutationPerturbation>: Left] {
        let commands = CarryGen.MutationPerturbation.allCases.filter(\.isHeldSide)
        let sets = (0..<(1 << commands.count)).map { mask in
            Set(commands.indices.filter { mask & (1 << $0) != 0 }.map { commands[$0] })
        }
        return Dictionary(uniqueKeysWithValues: sets.map { set in
            let old = results.report
            let mutants = old.mutants.filter { mutant in set.contains { $0.removes(mutant) } == false }
            let kept = set.isEmpty ? results : StoredMutation(report: Self.results(old, mutants: mutants))
            return (set, Left(results: kept, view: HeldView(mutants)))
        })
    }

    /// `report` with `mutants` for its own, its records, attachments and
    /// counts worked out from them, everything else kept.
    static func results(_ report: MutationReport, mutants: [Mutant]) -> MutationReport {
        MutationReport(
            collectedAt: report.collectedAt,
            complete: report.complete,
            listsNotCovered: report.listsNotCovered,
            mode: report.mode,
            base: report.base,
            files: report.files,
            runs: report.runs,
            suspectTests: report.suspectTests,
            mutants: mutants
        )
    }

    /// The hash the scans give the added file `path`, and its mutant.
    private static func hash(of path: String) -> String {
        ContentHash.sha256(Data(path.utf8))
    }

    /// H's results once `set`'s held-side commands remove their mutants,
    /// and what they say the carry compares.
    func left(by set: [CarryGen.MutationPerturbation]) -> Left {
        let commands = Set(set.filter(\.isHeldSide))
        guard let found = left[commands] else {
            preconditionFailure("the bases hold every set of held-side commands")
        }
        return found
    }
}
