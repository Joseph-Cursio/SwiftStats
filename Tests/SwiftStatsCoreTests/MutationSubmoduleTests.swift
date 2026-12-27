import Foundation
@testable import SwiftStatsCore
import Testing

/// Mutation results made with a submodule's files as they are on disk
/// (issue 63), through scans of the Mutation fixture's repository: they are
/// no commit's when the submodule has uncommitted changes, so they are no
/// `--since` base; a rescan keeps them, and a resume goes on, only while
/// the submodule is as it was; and a `--since` run says which submodules
/// changed since its base.
@Suite("Mutation submodules")
struct MutationSubmoduleTests {
    /// The submodule's folder.
    private static let folder = "Vendor/Core"

    /// Commits a submodule on the branch checked out in `harness`.
    private static func addSubmodule(to harness: SinceHarness) throws {
        try NestedCheckouts.addSubmodule(
            at: folder,
            of: harness.root,
            holding: ["Core.swift": WorkCopyHarness.swift],
            keptIn: harness.root.appendingPathComponent(".git/origins")
        )
        try SnapshotHarness.runGit(["commit", "-q", "-m", "Add a submodule"], in: harness.root)
    }

    /// Writes `text` to a file of the submodule its repository doesn't
    /// track, which git says nothing of outside it.
    private static func edit(_ harness: SinceHarness, _ text: String) throws {
        try NestedCheckouts.write(["\(folder)/New.swift": text], in: harness.root)
    }

    @Test("""
        results made with an uncommitted file in a submodule are no commit's: they are no base for --since, and \
        after another edit there a scan can't keep them
        """)
    func uncommitted() throws {
        let harness = try SinceHarness()
        defer { harness.remove() }
        try Self.addSubmodule(to: harness)
        try Self.edit(harness, WorkCopyHarness.swift)

        let first = try harness.base()
        let kept = try harness.workspace.scanWorkingTree(history: .skipped("test"))
        let head = String(try #require(first.snapshot.info.git.commit).prefix(10))
        let collected = try #require(first.snapshot.report.mutation?.collectedAt)
        try Self.edit(harness, WorkCopyHarness.changed)

        #expect(first.snapshot.info.git.isDirty)
        #expect(kept.snapshot.report.mutation == first.snapshot.report.mutation)
        #expect(throws: StoreError.mutationNotKept(
            snapshot: "Mutation at \(head) with uncommitted changes",
            collectedAt: collected,
            reason: "the uncommitted changes differ"
        )) {
            try harness.workspace.scanWorkingTree(history: .skipped("test"))
        }
        try FileManager.default.removeItem(at: harness.root.appendingPathComponent("\(Self.folder)/New.swift"))
        #expect(throws: StoreError.noMutationBase(
            "no snapshot of HEAD (\(head)); run scan --mutation at HEAD first"
        )) {
            try harness.workspace.scanWorkingTree(
                history: .skipped("test"),
                tiers: RequestedTiers(mutation: .since("HEAD"))
            )
        }
    }

    @Test("a resume is refused once a file was added in a submodule that was clean")
    func resume() throws {
        let harness = try SinceHarness()
        defer { harness.remove() }
        try Self.addSubmodule(to: harness)
        let failed = try harness.scan(
            "main",
            acting: SinceHarness.scenario("interrupted"),
            request: .full,
            in: harness.workspace
        )
        let pending = try PendingMutationRun.read(in: MutationDirectory(lookingIn: harness.root))
        try Self.edit(harness, WorkCopyHarness.swift)

        #expect(failed.snapshot.report.mutation == nil && pending?.resultsFile != nil)
        #expect(throws: ScanError.mutationRefused(PendingMutationRun.treeChangedReason)) {
            try harness.workspace.scanWorkingTree(
                history: .skipped("test"),
                tiers: RequestedTiers(mutation: .resume)
            )
        }
    }

    @Test("""
        a --since run names the submodule changed since its base, which carried verdicts weren't retested against, \
        and so does the resume that stores its results once a save was refused
        """)
    func sinceNote() throws {
        let harness = try SinceHarness()
        defer { harness.remove() }
        _ = try harness.base()
        try harness.repository.checkOut("since")
        try Self.addSubmodule(to: harness)
        let saving = harness.workspace.scanner.saving(
            MutationSaving { _, _, _ in
                // Nothing held to refuse.
            },
            index: nil
        )
        let git = GitReader.read(packageRoot: harness.root)
        let base = try MutationBase.select(revision: "main", lookup: MutationBase.Lookup(
            store: harness.workspace.store,
            package: "Mutation",
            root: harness.root,
            git: git
        ))
        try harness.fake.act(SinceHarness.scenario("since"))
        for request in [MutationRequest.since("main"), .resume] {
            let scan = try saving.scan(
                packageAt: harness.root,
                configurationFile: harness.workspace.configurationFile,
                git: git,
                ignoring: [],
                history: .skipped("test"),
                tiers: RequestedTiers(mutation: request).merging(with: base)
            )
            let status = scan.info.collectors.first { $0.name == MutationAdapter.name }
            #expect(status?.reason == "merged: 2 files retested since 37124375f4, 5 carried; 1 test file changed "
                + "since 37124375f4, so carried verdicts weren't retested against them; 1 submodule changed since "
                + "37124375f4 (`Vendor/Core`), so carried verdicts weren't retested against it")
        }
        #expect(harness.runs() == 2)
    }
}
