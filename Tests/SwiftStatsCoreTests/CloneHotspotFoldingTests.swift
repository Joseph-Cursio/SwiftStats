//
//  CloneHotspotFoldingTests.swift
//  SwiftStatsCoreTests
//
//  Clone hotspot's folding (PRD §8, issue 39): a class whose families all
//  lie in another's is listed through that one, and the share of classes
//  that are members is taken after folding. The near-miss classes holding
//  others have the larger mass, as merging the passes drops a class whose
//  every copy a stronger pass's class of no less mass already covers.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Clone hotspot: nested classes fold")
struct CloneHotspotFoldingTests {
    /// The signal over `classes` at `percent`, in a repository adding
    /// alpha, beta, gamma and delta together and then editing alpha twice
    /// and delta once, each alone.
    private static func signal(_ classes: [FakeClone], percent: Double = 10) throws -> SignalResult {
        let repository = try CloneRepository()
        defer { repository.remove() }
        try repository.commit(CopyFiles.files(["alpha", "beta", "gamma", "delta"], tweak: 1), "Add four", day: 0)
        try repository.commit(CopyFiles.files(["alpha"], tweak: 2), "Change alpha", day: 1)
        try repository.commit(CopyFiles.files(["alpha"], tweak: 3), "Change alpha again", day: 2)
        try repository.commit(CopyFiles.files(["delta"], tweak: 2), "Change delta", day: 3)
        try repository.report(classes)
        let id = try repository.scan()
        let workspace = try repository.workspace(withClones: true)
        let inputs = try workspace.signalInputs(for: try workspace.store.load(id: id))
        let thresholds = SignalThresholds(percents: ["clone-hotspot": percent])
        return try #require(
            SignalEngine.signals(of: inputs, thresholds: thresholds).first { $0.name == .cloneHotspot }
        )
    }

    @Test("a class inside another is listed once, through the larger one, and counted")
    func nested() throws {
        let signal = try Self.signal([
            CopyFiles.cloneClass(["alpha", "beta"]),
            CopyFiles.cloneClass(["alpha", "beta", "gamma"], run: "--type3", mass: 40)
        ])

        #expect(signal.items.map { $0.clone?.copies } == [3])
        #expect(signal.items.map(\.score) == [2])
        #expect(signal.candidates == 1)
        #expect(signal.rule == "top 10% of 1 classes by distinct non-sweep commits in the window editing their "
            + "copies, not those creating them; 1 classes nested in another are folded into it; "
            + "0 classes with a copy covering under 80% of its function are left out")
    }

    @Test("two passes finding the same copies give one item, the more specific pass's")
    func sameCopies() throws {
        let signal = try Self.signal([
            CopyFiles.cloneClass(["alpha", "beta"], run: "--type3", mass: 40),
            CopyFiles.cloneClass(["alpha", "beta"])
        ])

        #expect(signal.items.map { $0.clone?.pass } == [.subtree])
        #expect(signal.candidates == 1)
    }

    @Test("classes that only overlap are both listed")
    func overlapping() throws {
        let signal = try Self.signal([
            CopyFiles.cloneClass(["alpha", "beta"]),
            CopyFiles.cloneClass(["beta", "delta"], run: "--type3", mass: 30)
        ])

        #expect(signal.items.map(\.score) == [2, 1])
        #expect(signal.candidates == 2)
    }

    @Test("the members are a share of the classes left after folding")
    func shareAfterFolding() throws {
        let signal = try Self.signal(
            [
                CopyFiles.cloneClass(["alpha", "beta"]),
                CopyFiles.cloneClass(["alpha", "gamma"], run: "--sequence", mass: 30),
                CopyFiles.cloneClass(["alpha", "beta", "gamma"], run: "--type3", mass: 40),
                CopyFiles.cloneClass(["beta", "delta"])
            ],
            percent: 50
        )

        // Half of the two left is one; half of all four would be two.
        #expect(signal.candidates == 2)
        #expect(signal.items.map(\.score) == [2, 1])
        #expect(signal.members.map(\.score) == [2])
    }
}
