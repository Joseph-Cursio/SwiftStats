//
//  MutationMergePBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Planted defects for M1's checks (design D15), each written as a
//  function of the merge's own report: each outcome's condition broken
//  once (a selected production path, a hashless row, a path the base held
//  untested or held as production, a deleted path, a path the base held
//  unlisted, a respelling), each mark dropped, a deleted entry given a
//  hash and an entry hashed otherwise than the new tree, the base's
//  deleted entries
//  given an entry, a rows-only path's rows dropped, an unresolved path's
//  rows kept, a path moved out of production keeping its rows, a carried
//  row keeping its base placement or losing its reuse,
//  completeness ignoring an unresolved path, a copied run naming no base,
//  runs numbered from 1, a run nothing names copied, an edit moving
//  another path, and the files in byte order rather than NFC.
//

@testable import SwiftStatsCore
import Testing

extension MutationMergePBT {
    /// An entry change one planted defect makes: the path, and what its
    /// entry becomes (nil: dropped).
    struct EntryDefect: Sendable, CustomTestStringConvertible {
        /// The defect, as the test names it.
        let name: String
        /// The case it shows in.
        let input: MergeCase
        /// The path whose entry changes, as the merge spells it.
        let path: String
        /// What the entry becomes; nil drops it.
        let change: @Sendable (MutationFile) -> MutationFile?

        /// The defect's name.
        var testDescription: String {
            name
        }
    }

    /// The case in which `Caff.swift` is added beside the decomposed
    /// `Café.swift`, so that the files' NFC order differs from their byte
    /// order.
    static let nfcPair = MergeCase.commands(tree: [.caff: .add], held: [:], selected: [])

    /// The entry defects the outcome check must detect.
    static let entryDefects = [
        carrying("a selected production path carried", MergeSlot.signs.path),
        carrying("a hashless row carried", MergeSlot.normalizeB.path),
        carrying("a path the base held untested carried", MergeSlot.normalizeA.path),
        carrying("a changed production path carried", MergeSlot.bounds.path),
        EntryDefect(name: "a deleted path dropped", input: everyOutcome, path: MergeSlot.dormant.path) { _ in nil },
        carrying("a path the base held unlisted carried", MergeSlot.scale.path),
        unmarking("a selected test path unmarked", MergeSlot.boundsTests.path),
        unmarking("a deleted test path unmarked", MergeSlot.signTests.path),
        EntryDefect(name: "a respelling spelled as before", input: spellings, path: MergeSlot.precomposedCafe) { file in
            MutationFile(
                path: MergeSlot.decomposedCafe,
                sha256: file.sha256,
                disposition: file.disposition,
                changedTest: file.changedTest,
                run: file.run
            )
        },
        hashing("a deleted entry given a hash", MergeSlot.dormant.path, as: MergeBase.editedHash),
        hashing("an entry hashed otherwise than the new tree", MergeSlot.bounds.path, as: MergeBase.localHash)
    ]

    /// The defect `name`: `path`'s entry in `everyOutcome` hashed `sha256`.
    static func hashing(_ name: String, _ path: String, as sha256: String) -> EntryDefect {
        EntryDefect(name: name, input: everyOutcome, path: path) { file in
            MutationFile(
                path: file.path,
                sha256: sha256,
                disposition: file.disposition,
                changedTest: file.changedTest,
                run: file.run
            )
        }
    }

    /// The defect `name`: `path`'s entry in `everyOutcome` carried.
    static func carrying(_ name: String, _ path: String) -> EntryDefect {
        EntryDefect(name: name, input: everyOutcome, path: path) { file in
            MutationFile(
                path: file.path,
                sha256: file.sha256,
                disposition: .carried,
                changedTest: file.changedTest,
                run: 0
            )
        }
    }

    /// The defect `name`: `path`'s entry in `everyOutcome` unmarked.
    static func unmarking(_ name: String, _ path: String) -> EntryDefect {
        EntryDefect(name: name, input: everyOutcome, path: path) { file in
            MutationFile(
                path: file.path,
                sha256: file.sha256,
                disposition: file.disposition,
                changedTest: false,
                run: file.run
            )
        }
    }

    /// `report` with its files, rows, completeness and runs replaced.
    static func replacing(
        _ report: MutationReport,
        files: [MutationFile],
        mutants: [Mutant],
        complete: Bool,
        runs: [MutationRunRecord]
    ) -> MutationReport {
        MutationReport(
            collectedAt: report.collectedAt,
            complete: complete,
            listsNotCovered: report.listsNotCovered,
            mode: report.mode,
            base: report.base,
            files: files,
            runs: runs,
            suspectTests: report.suspectTests,
            mutants: mutants,
            records: report.records,
            attachments: report.attachments,
            everyMutant: report.everyMutant,
            dropped: report.dropped,
            unmapped: report.unmapped
        )
    }

    /// `report` with its files replaced.
    static func replacing(_ report: MutationReport, files: [MutationFile]) -> MutationReport {
        replacing(report, files: files, mutants: report.mutants, complete: report.complete, runs: report.runs)
    }

    /// `report` with its rows replaced.
    static func replacing(_ report: MutationReport, mutants: [Mutant]) -> MutationReport {
        replacing(report, files: report.files, mutants: mutants, complete: report.complete, runs: report.runs)
    }

    /// `report` with its runs replaced.
    static func replacing(_ report: MutationReport, runs: [MutationRunRecord]) -> MutationReport {
        replacing(report, files: report.files, mutants: report.mutants, complete: report.complete, runs: runs)
    }

    @Test("M1's outcome check detects a planted defect", arguments: entryDefects)
    func outcomeCheckDetects(_ defect: EntryDefect) throws {
        let base = try MergeBase.shared()
        let run = try base.applying(defect.input)
        let report = Self.merged(run, mapper: base.mapper).report
        let files = report.files.compactMap { file in
            Array(file.path.utf8) == Array(defect.path.utf8) ? defect.change(file) : file
        }
        let respelled = files.map { Array($0.path.utf8) } != report.files.map { Array($0.path.utf8) }
        #expect(files != report.files || respelled)

        PlantedDefect.expectDetected(defect.name, sourceLocation: #_sourceLocation) {
            Self.checkOutcome(run.states, report: Self.replacing(report, files: files))
        }
    }

    @Test("""
        M1's conservation check detects planted defects: a path the base lists deleted given an entry, a rows-only \
        path's rows dropped, an unresolved path's rows kept, a path moved out of production keeping its rows
        """)
    func conservationCheckDetects() throws {
        let base = try MergeBase.shared()
        let listed = try base.applying(MergeCase.commands(tree: [:], held: [.caff: .heldDeleted], selected: []))
        let report = Self.merged(listed, mapper: base.mapper).report
        let caff = MergeSlot.caff.path
        let deleted = MutationFile(path: caff, sha256: nil, disposition: .deleted, changedTest: false, run: nil)
        PlantedDefect.expectDetected("a path the base lists deleted given an entry", sourceLocation: #_sourceLocation) {
            Self.checkConservation(listed, report: Self.replacing(report, files: report.files + [deleted]))
        }
        let run = try base.applying(Self.everyOutcome)
        let merged = Self.merged(run, mapper: base.mapper).report
        let dropped = merged.mutants.filter { $0.path != MergeSlot.unused.path }
        PlantedDefect.expectDetected("a rows-only path's rows dropped", sourceLocation: #_sourceLocation) {
            Self.checkConservation(run, report: Self.replacing(merged, mutants: dropped))
        }
        let unresolved = run.base.report.mutants.filter { $0.path == MergeSlot.bounds.path }
        PlantedDefect.expectDetected("an unresolved path's rows kept", sourceLocation: #_sourceLocation) {
            Self.checkConservation(run, report: Self.replacing(merged, mutants: merged.mutants + unresolved))
        }
        let movedOut = run.base.report.mutants.filter { $0.path == MergeSlot.boundsTests.path }
        #expect(movedOut.isEmpty == false)
        let name = "a path moved out of production keeping its rows"
        PlantedDefect.expectDetected(name, sourceLocation: #_sourceLocation) {
            Self.checkConservation(run, report: Self.replacing(merged, mutants: merged.mutants + movedOut))
        }
    }

    @Test("""
        M1's conservation check detects planted defects: a carried row keeping the placement the base held, or \
        losing the reuse of its result
        """)
    func conservationCheckDetectsCarriedFields() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(MergeCase.unchanged)
        let merged = Self.merged(run, mapper: base.mapper).report
        let cafe = MergeModel.normal(MergeSlot.decomposedCafe)
        let held = try #require(run.base.report.mutants.first { MergeModel.normal($0.path) == cafe })
        let carried = try #require(merged.mutants.first { MergeModel.normal($0.path) == cafe })
        #expect(held.reused && carried.reused && (held.place, held.owner) != (carried.place, carried.owner))
        let stale = merged.mutants.map { $0 == carried ? Self.edited(held, run: carried.run, carried: true) : $0 }
        PlantedDefect.expectDetected("a carried row keeping its base placement", sourceLocation: #_sourceLocation) {
            Self.checkConservation(run, report: Self.replacing(merged, mutants: stale))
        }
        let unreused = merged.mutants.map { $0 == carried ? MergeBase.reusing($0, reused: false) : $0 }
        PlantedDefect.expectDetected("a carried row losing its reuse", sourceLocation: #_sourceLocation) {
            Self.checkConservation(run, report: Self.replacing(merged, mutants: unreused))
        }
    }

    @Test("""
        M1's referential integrity check detects planted defects: a copied run naming no base, runs numbered from \
        1, a run nothing names copied
        """)
    func referencesCheckDetects() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.everyOutcome)
        let report = Self.merged(run, mapper: base.mapper).report
        #expect(report.runs.isEmpty == false)
        let unnamed = report.runs.map { $0.renumbered($0.ordinal, carriedFrom: nil) }
        PlantedDefect.expectDetected("a copied run naming no base", sourceLocation: #_sourceLocation) {
            Self.checkReferences(run, report: Self.replacing(report, runs: unnamed))
        }
        let shifted = report.runs.map { $0.renumbered($0.ordinal + 1, carriedFrom: run.base.source) }
        PlantedDefect.expectDetected("runs numbered from 1", sourceLocation: #_sourceLocation) {
            Self.checkReferences(run, report: Self.replacing(report, runs: shifted))
        }
        let edited = try base.applying(Self.everyProductionEdited)
        let none = Self.merged(edited, mapper: base.mapper).report
        let copied = edited.base.report.runs.map { $0.renumbered($0.ordinal, carriedFrom: edited.base.source) }
        #expect(none.runs.isEmpty && copied.isEmpty == false)
        PlantedDefect.expectDetected("a run nothing names copied", sourceLocation: #_sourceLocation) {
            Self.checkReferences(edited, report: Self.replacing(none, runs: copied))
        }
    }

    @Test("""
        M1's biconditional, locality and order checks detect planted defects: complete despite an unresolved path, \
        an edit moving another path, the files in byte order
        """)
    func otherChecksDetect() throws {
        let base = try MergeBase.shared()
        let run = try base.applying(Self.everyOutcome)
        let merged = Self.merged(run, mapper: base.mapper)
        let report = merged.report
        PlantedDefect.expectDetected("complete despite an unresolved path", sourceLocation: #_sourceLocation) {
            let complete = Self.replacing(
                report,
                files: report.files,
                mutants: report.mutants,
                complete: true,
                runs: report.runs
            )
            return Self.checkComplete(run.states, results: run.runResults, report: complete)
        }
        let local = Self.local(run, mapper: base.mapper).report
        let moved = local.files.map { file in
            MergeModel.normal(file.path) == run.localPath || file.disposition != .carried
                ? file
                : MutationFile(path: file.path, sha256: nil, disposition: .unresolved, changedTest: false, run: nil)
        }
        PlantedDefect.expectDetected("an edit moving another path", sourceLocation: #_sourceLocation) {
            Self.checkLocality(run, merged: merged.report, local: Self.replacing(local, files: moved))
        }
        let pair = try base.applying(Self.nfcPair)
        let paired = Self.merged(pair, mapper: base.mapper)
        let bytes = paired.report.files.sorted { Array($0.path.utf8).lexicographicallyPrecedes(Array($1.path.utf8)) }
        #expect(bytes != paired.report.files)
        let planted = MutationMerge.Merged(report: Self.replacing(paired.report, files: bytes), notes: paired.notes)
        PlantedDefect.expectDetected("the files in byte order", sourceLocation: #_sourceLocation) {
            Self.checkOrder(planted, reordered: planted)
        }
    }
}
