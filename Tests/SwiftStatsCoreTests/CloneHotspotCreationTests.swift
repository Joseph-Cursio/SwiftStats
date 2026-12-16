//
//  CloneHotspotCreationTests.swift
//  SwiftStatsCoreTests
//
//  What clone hotspot (PRD §8) leaves out as creating a copy rather than
//  editing one (issue 39): each family's own creating commit, whichever
//  commit that is, and nothing else.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Clone hotspot: creating a copy isn't an edit")
struct CloneHotspotCreationTests {
    @Test("copies only ever added, each by its own commit, score 0 and aren't listed")
    func onlyAdded() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let names = ["alpha", "beta", "gamma"]
        for (day, name) in names.enumerated() {
            try repository.commit(CopyFiles.files([name], tweak: 1), "Add \(name)", day: day)
        }
        try repository.report([CopyFiles.cloneClass(names)])
        let id = try repository.scan()

        let snapshot = try repository.workspace(withClones: true).store.load(id: id)
        let computed = try #require(CloneHotspot.compute(snapshot, thresholds: SignalThresholds()))
        let signal = try repository.signal(.cloneHotspot, id: id)

        // Each copy's one change is its creation, which history still counts.
        #expect(snapshot.familyHistory.map(\.changes) == [1, 1, 1])
        #expect(computed.scored.map(\.score) == [0])
        #expect(signal.candidates == 1)
        #expect(signal.items.isEmpty)
    }

    @Test("a commit creating one copy and editing another counts once, for the edit")
    func createsAndEdits() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        try repository.commit(CopyFiles.files(["alpha"], tweak: 1), "Add alpha", day: 0)
        try repository.commit(CopyFiles.files(["beta"], tweak: 1), "Add beta", day: 1)
        try repository.commit(CopyFiles.files(["alpha", "gamma"], tweak: 2), "Change alpha and add gamma", day: 2)
        try repository.report([CopyFiles.cloneClass(["alpha", "beta", "gamma"])])

        let signal = try repository.signal(.cloneHotspot, id: try repository.scan())

        #expect(signal.items.map(\.score) == [1])
    }

    @Test("a copy created by a sweep keeps every edit after it")
    func createdBySweep() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let added = CopyFiles.files(["alpha", "beta"], tweak: 1)
        let sweep = try repository.commit(added, "Add both", day: 0)
        try repository.commit([".git-blame-ignore-revs": sweep + "\n"], "Ignore the addition", day: 1)
        try repository.commit(CopyFiles.files(["alpha"], tweak: 2), "Change alpha", day: 2)
        try repository.commit(CopyFiles.files(["alpha"], tweak: 3), "Change alpha again", day: 3)
        try repository.report([CopyFiles.cloneClass(["alpha", "beta"])])
        let id = try repository.scan()

        let snapshot = try repository.workspace(withClones: true).store.load(id: id)
        let signal = try repository.signal(.cloneHotspot, id: id)

        #expect(snapshot.historyCommits.map(\.sweep) == [false, false, true])
        #expect(signal.items.map(\.score) == [2])
    }

    @Test("a copy moved to another file keeps the creation it had, so only its edits count")
    func movedCopy() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let added = CopyFiles.files(["alpha", "beta"], tweak: 1)
        try repository.commit(added, "Add both", day: 0)
        try repository.commit(CopyFiles.files(["alpha"], tweak: 2), "Change alpha", day: 1)
        try repository.repository.move(CopyFiles.path("alpha"), to: CopyFiles.path("moved"))
        _ = try repository.repository.commit("Move alpha", day: 2)
        try repository.report([
            FakeClone(
                run: "default",
                mass: 30,
                spans: [(CopyFiles.path("moved"), CopyFiles.lines), (CopyFiles.path("beta"), CopyFiles.lines)]
            )
        ])

        let signal = try repository.signal(.cloneHotspot, id: try repository.scan())

        #expect(signal.items.map(\.score) == [1])
    }

    @Test("a copy added in a merge commit, whose creation history doesn't hold, keeps every edit")
    func addedInMerge() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let git = repository.repository
        try repository.commit(CopyFiles.files(["beta"], tweak: 1), "Add beta", day: 0)
        let trunk = try git.git(["rev-parse", "--abbrev-ref", "HEAD"])
        _ = try git.git(["checkout", "-q", "-b", "side"])
        try repository.commit(CopyFiles.files(["other"], tweak: 1), "Add other", day: 1)
        _ = try git.git(["checkout", "-q", trunk])
        _ = try git.git(["merge", "--no-ff", "--no-commit", "side"])
        try repository.commit(CopyFiles.files(["alpha"], tweak: 1), "Merge side, adding alpha", day: 2)
        try repository.commit(CopyFiles.files(["alpha"], tweak: 2), "Change alpha", day: 3)
        try repository.report([CopyFiles.cloneClass(["alpha", "beta"])])
        let id = try repository.scan()

        let snapshot = try repository.workspace(withClones: true).store.load(id: id)
        let alpha = try #require(snapshot.familyHistory.first { $0.file == CopyFiles.path("alpha") })
        let signal = try repository.signal(.cloneHotspot, id: id)

        #expect(alpha.firstSeen == nil)
        #expect(signal.items.map(\.score) == [1])
    }

    @Test("edits before the window don't count")
    func beforeWindow() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        try repository.commit(CopyFiles.files(["alpha", "beta"], tweak: 1), "Add both", day: 0)
        try repository.commit(CopyFiles.files(["alpha"], tweak: 2), "Change alpha", day: 1)
        try repository.commit(CopyFiles.files(["alpha"], tweak: 3), "Change alpha again", day: 200)
        try repository.report([CopyFiles.cloneClass(["alpha", "beta"])])

        let signal = try repository.signal(.cloneHotspot, id: try repository.scan())

        #expect(signal.items.map(\.score) == [1])
    }
}
