//
//  EarlierCopies.swift
//  SwiftStatsCore
//
//  The pool of divergent clones (PRD §8): an earlier snapshot's clone
//  classes, each copy's units matched to the families holding them now,
//  with whether each changed since: first by history and the diff, which
//  say whose code to read, then by that code.
//

/// An earlier snapshot's clone classes with their copies as they are now.
struct EarlierCopies: Hashable, Sendable {
    /// A clone class with its copies as they are now.
    struct Copies: Hashable, Sendable {
        /// The class in the earlier snapshot.
        let cloneClass: CloneClass
        /// The units of each copy that has a family now.
        var units: [[CopyUnit]]
    }

    /// The fewest copies with a family now that put a class in the pool.
    static let minimumCopies = 2

    /// The classes with enough copies left.
    private(set) var classes: [Copies]
    /// How many copies were left out.
    let skipped: Int

    /// The classes of `earlier`, the snapshot `inputs` compares with.
    init(of earlier: StoredSnapshot, inputs: SignalInputs) {
        let old = FamilyIndex(earlier.functions)
        let matched = Dictionary(
            FamilyMatcher.match(old: old.families, new: FamilyIndex(inputs.snapshot.functions).families)
                .matches.map { ($0.old.identity, $0.new) }
        ) { first, _ in first }
        let history = FamilyCommits(inputs.snapshot)
        let read = earlier.cloneClasses.map { cloneClass in
            let copies = cloneClass.instances.map { instance in
                Self.copyUnits(
                    old.units(of: instance),
                    matched: matched,
                    history: history,
                    hunks: inputs.hunks[instance.file] ?? [],
                    inputs: inputs
                )
            }
            return Copies(cloneClass: cloneClass, units: copies.filter { $0.isEmpty == false })
        }
        classes = read.filter { $0.units.count >= Self.minimumCopies }
        skipped = read.reduce(0) { $0 + $1.cloneClass.instances.count - $1.units.count }
    }

    /// The units of a copy matched to their families now, with whether
    /// each changed; none when the copy has none, or when a unit has no
    /// production family outside generated files now, or one whose history
    /// isn't known (uncommitted), so the copy is skipped rather than read
    /// as unchanged. `hunks` are its file's.
    private static func copyUnits(
        _ units: [CloneUnit],
        matched: [String: FunctionFamily],
        history: FamilyCommits,
        hunks: [DiffHunk],
        inputs: SignalInputs
    ) -> [CopyUnit] {
        var copy: [CopyUnit] = []
        for unit in units {
            guard let family = matched[unit.family.identity],
                  history.isProduction(family),
                  history.row(FamilyRef(family))?.changes != nil else {
                return []
            }
            let changes = history.changes(of: FamilyRef(family)).filter { inputs.since.contains($0.hash) }
            let commits = changes.filter { $0.sweep == false }
            let swept = commits.count < changes.count
            let changed = commits.isEmpty == false
                && hunks.contains { $0.overlaps(lower: unit.start, upper: unit.end) }
            copy.append(CopyUnit(unit: unit, family: family, commits: commits, swept: swept, changed: changed))
        }
        return copy
    }

    /// The copies, each unit changed only when `code` shows that a commit
    /// edited it too.
    func judged(by code: CopyCode) -> Self {
        var judged = self
        judged.classes = classes.map { copies in
            Copies(cloneClass: copies.cloneClass, units: copies.units.map { $0.map { $0.judged(by: code) } })
        }
        return judged
    }
}
