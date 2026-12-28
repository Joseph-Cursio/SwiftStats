import Foundation
@testable import SwiftStatsCore
import Testing

/// What a snapshot stored before store v12 says of tests changed with the
/// code (PRD §7.13, §8): it counted only the test files matching a function
/// by name (issue 180).
@Suite("Test changes in an older snapshot")
struct TestChangesMigrationTests {
    /// Tests not keeping up among `signals`.
    private static func signal(_ signals: [SignalResult]) throws -> SignalResult {
        try #require(signals.first { $0.name == .testsNotKeepingUp })
    }

    /// The history of the function `area()` in `snapshot`.
    private static func area(_ snapshot: StoredSnapshot) throws -> FamilyHistoryRow {
        try #require(snapshot.familyHistory.first { $0.family.contains("func area()") })
    }

    @Test("""
        a v11 store migrates to v12: how many changes came with any test change is unknown, all else is kept, and \
        tests not keeping up is left out until the next scan
        """)
    func migration() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write(["Tests/LibTests/ShapeTests.swift": "func testArea() {}\n"])
        for step in 0..<3 {
            try repository.write(["Sources/Lib/Shape.swift": HistorySources.area(extra: "_ = \(step)\n        ")])
            try repository.commit("Change the shape, \(step)", day: step)
        }
        let store = repository.root.appendingPathComponent(".git/older.sqlite")
        let workspace = {
            try SnapshotWorkspace(
                packageRoot: repository.root,
                configurationFile: nil,
                storeOverride: store.path,
                build: SnapshotHarness.build,
                describer: HistoryRepository.DiskDescriber(),
                tools: SnapshotHarness.noTools
            )
        }
        let id = try workspace().scanWorkingTree().id
        let current = try SnapshotStore(at: store).load(id: id)
        let counted = try Self.signal(try workspace().signals(id: id))

        let downgrade = StoreDowngrade.undoingVersion12 + ["PRAGMA user_version = 11"]
        try SnapshotHarness.sqlite(store, downgrade.joined(separator: "; "))
        let migrated = try SnapshotStore(at: store).load(id: id)
        let older = try Self.signal(try workspace().signals(id: id))
        let rescanned = try Self.signal(try workspace().signals(id: try workspace().scanWorkingTree().id))

        #expect(try Self.area(current).anyTestChanges == 1)
        #expect(migrated.familyHistory.allSatisfy { $0.anyTestChanges == nil })
        #expect(migrated.familyHistory.map(\.testChanges) == current.familyHistory.map(\.testChanges))
        #expect(counted.leftOut == nil && counted.items.isEmpty)
        #expect(older.leftOut == "this snapshot's history counts only changes to test files named for a function's "
            + "file or type; check out its commit and scan it again to count any test file")
        #expect(rescanned == counted)
    }
}
