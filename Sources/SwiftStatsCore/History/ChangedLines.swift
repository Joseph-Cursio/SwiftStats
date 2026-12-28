//
//  ChangedLines.swift
//  SwiftStatsCore
//
//  Which lines a commit took out of a function and which it put in (PRD
//  §7.13), so a fix can be told from another that changes what the first
//  one wrote.
//

/// The lines a commit took out of a function family and put in, each by the
/// hash of its text (`HistoryParser`).
struct ChangedLines: Hashable, Sendable {
    /// The lines only the version before has.
    let removed: Set<UInt64>
    /// The lines only the version after has.
    let added: Set<UInt64>

    /// What changed between the lines `old` and `new`.
    init(from old: Set<UInt64>, to new: Set<UInt64>) {
        removed = old.subtracting(new)
        added = new.subtracting(old)
    }

    /// Whether this change, the later one, takes out a line `earlier` put
    /// in, or puts back one it took out.
    func revises(_ earlier: Self) -> Bool {
        removed.isDisjoint(with: earlier.added) == false || added.isDisjoint(with: earlier.removed) == false
    }
}
