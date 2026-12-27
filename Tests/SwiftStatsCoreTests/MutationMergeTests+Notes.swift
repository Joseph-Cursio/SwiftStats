//
//  MutationMergeTests+Notes.swift
//  SwiftStatsCoreTests
//
//  The `--since` merge's notes and its word on listing code no test ran
//  (M6, design §6.1), on `MutationMergeTests`' base: two changed files a
//  run selected and wrote no results for are noted in the plural, and a
//  run that copies no run keeps the base's word.
//

@testable import SwiftStatsCore
import Testing

extension MutationMergeTests {
    @Test("""
        two changed production files a run selected but wrote no results file for hold no mutant SwiftMutator tests, \
        a note says, in the plural
        """)
    func unlistedFilesNote() throws {
        let (harness, base) = try Self.base()
        defer { harness.remove() }
        let changed = ["Sources/Core/Bounds.swift", "Sources/Extras/Scale.swift"]
        var tree = Self.tree(of: base)
        for path in changed {
            tree[path] = String(repeating: "e", count: 64)
        }

        let merged = Self.merged(harness, base: base, tree: tree, selection: changed)

        #expect(changed.allSatisfy { Self.disposition($0, in: merged.report) == .unlisted })
        #expect(merged.notes == [
            "merged: 0 files retested since 37124375f4, 5 carried",
            "2 changed files hold no mutant SwiftMutator tests, so their code no test ran isn't listed"
        ])
    }

    @Test("""
        a run that copies no run keeps the base's word on listing code no test ran: a base whose build didn't list \
        it, every production file changed and selected with no results file, merges to results that don't list it
        """)
    func notListedKept() throws {
        let (harness, full) = try Self.base()
        defer { harness.remove() }
        let old = full.report
        let unlisting = MutationReport(
            collectedAt: old.collectedAt,
            complete: old.complete,
            listsNotCovered: false,
            mode: old.mode,
            base: old.base,
            files: old.files,
            runs: old.runs,
            suspectTests: old.suspectTests,
            mutants: old.mutants
        )
        let base = MutationBase(revision: "main", commit: Self.commit, report: unlisting, options: [])
        var tree = Self.tree(of: base)
        let production = tree.keys.filter(harness.mapper.isProduction).sorted()
        for path in production {
            tree[path] = String(repeating: "e", count: 64)
        }

        let merged = Self.merged(harness, base: base, tree: tree, selection: production)

        #expect(production.isEmpty == false && old.listsNotCovered)
        #expect(merged.report.runs.isEmpty)
        #expect(merged.report.listsNotCovered == false)
    }

    @Test("the submodules changed since the base are named, in the plural when there are more than one")
    func submodulesNote() throws {
        let (harness, base) = try Self.base()
        defer { harness.remove() }
        let changes = MutationChanges(
            selection: [],
            tree: Self.tree(of: base),
            submodules: ["Vendor/Core", "Vendor/Side"]
        )

        let merged = MutationMerge(base: base, mapper: harness.mapper, changes: changes)
            .merged(results: nil, run: nil, suspects: .unjudged)

        #expect(merged.notes == [
            "merged: 0 files retested since 37124375f4, 7 carried",
            "2 submodules changed since 37124375f4 (`Vendor/Core`, `Vendor/Side`), so carried verdicts weren't "
                + "retested against them"
        ])
    }
}
