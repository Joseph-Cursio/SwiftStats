//
//  FamilyHistory.swift
//  SwiftStatsCore
//
//  One function family's history up to the analysed commit.
//

/// One function family's history, up to the analysed commit.
public struct FamilyHistory: Codable, Hashable, Sendable {
    /// The family's id: its root's key, or a computed property's key.
    public let family: String
    /// The family's file.
    public let file: String
    /// Where the family starts.
    public let line: Int
    /// Whether its file is generated.
    public let generated: Bool
    /// Commits in the window that changed it, sweeps aside; null when
    /// the family has no history.
    public let changes: Int?
    /// Sweeps in the window that changed it.
    public let sweepChanges: Int?
    /// Commits that ever changed it, sweeps included.
    public let allChanges: Int?
    /// Fix commits in the window that changed it, the one that added it
    /// aside. Those that only their merge calls fixes count once per merge.
    public let fixes: Int?
    /// Fix commits that ever changed it, counted alike.
    public let allFixes: Int?
    /// Fix commits weighted by age: each counts 0.5^(age / half-life).
    public let fixScore: Double?
    /// Fixes per change in the window, to four decimal places, held
    /// between 0.0001 and 0.9999 when some but not all were fixes; null
    /// when it had no changes.
    public let fixRate: Double?
    /// Revert commits in the window that touched it.
    public let reverts: Int?
    /// Fixes in the window that changed a line of it which another fix had
    /// changed within the repeat window.
    public let repeatedFixes: Int?
    /// Of its changes in the window, those that also changed a test file matching it by name.
    public let testChanges: Int?
    /// Of its changes in the window, those whose commit also changed a test
    /// file, whatever its name; null when the family has no history, and in
    /// a report stored before store v12.
    public let anyTestChanges: Int?
    /// Whether a test file matching it by name exists.
    public let hasTests: Bool
    /// When it first appeared.
    public let firstSeen: String?
    /// When it last changed.
    public let lastChanged: String?
    /// How surely its history was traced.
    public let tracedBy: TracedBy
    /// The commits that changed it, sweeps included, as positions in the
    /// history's `commitLog`; null when the family has no history.
    public let changedBy: CommitOrdinals?
}
