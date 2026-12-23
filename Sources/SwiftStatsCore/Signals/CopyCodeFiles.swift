//
//  CopyCodeFiles.swift
//  SwiftStatsCore
//
//  The files whose code divergent clones (PRD §8) needs to settle what
//  history and the diff leave open, so that a report reads those alone:
//  each copy that reads as changed, before and now; where a sweep changed
//  its function too, what the other commits did to it; and the functions
//  paired by signature with one that reads as changed.
//

/// The files to read at each of the two snapshots' commits.
struct CopyCodeFiles {
    /// The module of each file to read at the earlier snapshot's commit,
    /// by path.
    private(set) var earlier: [String: String] = [:]
    /// The module of each file to read at the snapshot's commit, by path.
    private(set) var now: [String: String] = [:]
    /// The module of each file to read on both sides of each commit
    /// between them that changed it, by path, by the commit's hash.
    private(set) var between: [String: [String: String]] = [:]

    /// The files `copies`, not judged by their code yet, need.
    init(_ earlierCopies: EarlierCopies) {
        for copies in earlierCopies.classes {
            for unit in copies.units.flatMap(\.self) where unit.changed {
                add(unit)
                // Both paths: the commit holds an uncommitted move where it was.
                let paths = [unit.unit.family.file, unit.family.file]
                paths.forEach { now[$0] = unit.family.module }
                for commit in unit.swept ? unit.commits : [] {
                    paths.forEach { between[commit.hash, default: [:]][$0] = unit.family.module }
                }
            }
            let slots = CloneSlots.compared(copies.cloneClass.pass, copies: copies.units)
            for slot in slots where slot.contains(where: \.changed) {
                slot.forEach { add($0) }
            }
        }
    }

    /// Adds the file that held `unit` in the earlier snapshot.
    private mutating func add(_ unit: CopyUnit) {
        earlier[unit.unit.family.file] = unit.unit.family.module
    }
}
