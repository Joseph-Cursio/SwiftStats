//
//  MergeBase.swift
//  SwiftStatsCoreTests
//
//  The base M1's commands act on (test design §5.2), set up as
//  `MutationMergeTests` sets up its own: a copy of the Mutation fixture,
//  measured, its mapper, and the recorded full run's results mapped onto it
//  and normalised as the store holds them, at the fixture's `main`. Two
//  changes keep a merge cheap and add what the fixture lacks: each
//  production file keeps its first two mutants in report order (a merge
//  places every carried row again, about 30 µs each in a debug build, and
//  a file's later rows add nothing the first two don't; the base is still
//  one a full run could hold, complete), and the base holds `Café.swift`,
//  spelled decomposed, tested by its run with one mutant (a copy of the
//  first mutant, moved to that path, its result reused from an earlier run
//  as SwiftMutator records one), so a respelling and the NFC order have a
//  path to act on, and a carried row whose placement and reuse the merge
//  must redo and keep: the copy keeps the first mutant's placement, which
//  this scan's records don't give a path they lack. The package is removed as soon as it is
//  measured: the mapper places mutants on the measured files, never on
//  disk. Built once per process.
//

import Foundation
@testable import SwiftStatsCore

/// The base M1's commands act on, and the mapper onto the package.
struct MergeBase: Sendable {
    /// Why the base couldn't be built.
    enum Failure: Error {
        /// The recorded run holds no mutant to copy.
        case noTemplate
    }

    /// The hex digits of a SHA-256. Forced.
    static let hashLength = 64
    /// The fixture's `main`, as the recordings name it.
    static let commit = "37124375f4e9e6e1429daf2651e47fc91132142f"
    /// The mutants each production file keeps. Assumed: two rows per file
    /// let a hash be stripped from one and kept on the other.
    static let rowsPerFile = 2
    /// The hash of `Café.swift` in the base.
    static let cafeHash = String(repeating: "c", count: hashLength)
    /// The hash an edit gives a path.
    static let editedHash = String(repeating: "e", count: hashLength)
    /// The hash an added path has.
    static let addedHash = String(repeating: "a", count: hashLength)
    /// The hash the locality check gives the path it edits: no command
    /// gives it, so it differs from the path's hash in every case.
    static let localHash = String(repeating: "f", count: hashLength)
    /// The base, built once.
    static let built = Result { try build() }

    /// Places mutants on the measured copy of the fixture.
    let mapper: MutationMapper
    /// The base's results, as the store holds them.
    let report: MutationReport

    /// The base, built once.
    static func shared() throws -> Self {
        try built.get()
    }

    /// `report` as the base snapshot at `commit`, the revision naming it
    /// `main` for the fixture's and the commit's first ten hex digits
    /// otherwise (as a later `--since` run in a chain names its base).
    static func base(_ report: MutationReport, at snapshot: String) -> MutationBase {
        let revision = snapshot == commit ? "main" : MutationBase.short(snapshot)
        return MutationBase(revision: revision, commit: snapshot, report: report, options: [])
    }

    /// `mutant` with no file hash.
    static func hashless(_ mutant: Mutant) -> Mutant {
        copy(mutant, path: mutant.path, fileSHA256: nil)
    }

    /// `mutant` with its result reused from an earlier run (`reusedFrom`)
    /// when `reused`, else tested by its own.
    static func reusing(_ mutant: Mutant, reused: Bool) -> Mutant {
        Mutant(
            path: mutant.path,
            line: mutant.line,
            column: mutant.column,
            occurrence: mutant.occurrence,
            operatorID: mutant.operatorID,
            anchor: mutant.anchor,
            verdict: mutant.verdict,
            outcome: mutant.outcome,
            activated: mutant.activated,
            endedBy: mutant.endedBy,
            exitStatus: mutant.exitStatus,
            killedBy: mutant.killedBy,
            killedByComplete: mutant.killedByComplete,
            failedTestCount: mutant.failedTestCount,
            suspectOnly: mutant.suspectOnly,
            fileSHA256: mutant.fileSHA256,
            before: mutant.before,
            after: mutant.after,
            description: mutant.description,
            run: mutant.run,
            session: mutant.session,
            durationSeconds: mutant.durationSeconds,
            carried: mutant.carried,
            reused: reused,
            rerun: mutant.rerun,
            place: mutant.place,
            owner: mutant.owner,
            reason: mutant.reason
        )
    }

    /// `mutant` at `path`, its file hashed to `fileSHA256`.
    static func copy(_ mutant: Mutant, path: String, fileSHA256: String?) -> Mutant {
        Mutant(
            path: path,
            line: mutant.line,
            column: mutant.column,
            occurrence: mutant.occurrence,
            operatorID: mutant.operatorID,
            anchor: mutant.anchor,
            verdict: mutant.verdict,
            outcome: mutant.outcome,
            activated: mutant.activated,
            endedBy: mutant.endedBy,
            exitStatus: mutant.exitStatus,
            killedBy: mutant.killedBy,
            killedByComplete: mutant.killedByComplete,
            failedTestCount: mutant.failedTestCount,
            suspectOnly: mutant.suspectOnly,
            fileSHA256: fileSHA256,
            before: mutant.before,
            after: mutant.after,
            description: mutant.description,
            run: mutant.run,
            session: mutant.session,
            durationSeconds: mutant.durationSeconds,
            carried: mutant.carried,
            reused: mutant.reused,
            rerun: mutant.rerun,
            place: mutant.place,
            owner: mutant.owner,
            reason: mutant.reason
        )
    }

    /// The base: the recorded full run mapped onto a measured copy of the
    /// fixture, two rows per production file, and `Café.swift` added.
    private static func build() throws -> Self {
        let harness = try MappingHarness.mutation()
        defer { harness.remove() }
        let (results, suspects) = try MappingHarness.fullRun(of: MutationFixture.directory)
        let recorded = MutationRows.normalized(harness.report(results, suspects: suspects))
        guard let template = recorded.mutants.first else {
            throw Failure.noTemplate
        }
        let kept = Dictionary(grouping: recorded.mutants, by: \.path).values.flatMap { $0.prefix(rowsPerFile) }
        let cafe = MutationFile(
            path: MergeSlot.decomposedCafe,
            sha256: cafeHash,
            disposition: .tested,
            changedTest: false,
            run: template.run
        )
        let held = MappingHarness.rebuilt(
            recorded,
            complete: true,
            files: recorded.files + [cafe],
            mutants: kept + [
                reusing(copy(template, path: MergeSlot.decomposedCafe, fileSHA256: cafeHash), reused: true)
            ]
        )
        return Self(mapper: harness.mapper, report: MutationRows.normalized(held))
    }

    /// The base's entry for `slot`, nil for a path it lacks.
    func file(of slot: MergeSlot) -> MutationFile? {
        report.files.first { $0.path == slot.path }
    }

    /// The base's rows at `slot`'s path, in report order.
    func rows(of slot: MergeSlot) -> [Mutant] {
        report.mutants.filter { $0.path == slot.path }
    }
}
