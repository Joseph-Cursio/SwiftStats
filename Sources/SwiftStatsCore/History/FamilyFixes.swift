//
//  FamilyFixes.swift
//  SwiftStatsCore
//
//  The fixes among one family's changes (PRD §7.13). The commit that added
//  a function fixed nothing in it, and neither did the rest of its branch
//  unless a commit says so itself. Commits that only their merge calls
//  fixes count as one, since not every commit of such a branch is one. A
//  fix is repeated when it changes lines that an earlier one wrote.
//

/// One family's fixes.
struct FamilyFixes {
    /// A piece of work.
    private enum Work: Hashable {
        /// A commit no merge brought in, by its position.
        case commit(Int)
        /// What the merge of this hash brought in.
        case merge(String)
    }

    /// The positions of the commits that count, newest first.
    let counted: [Int]
    /// The positions of all its fix commits, newest first.
    private let all: [Int]
    /// Its lineage.
    private let lineage: Lineage
    /// Each commit's facts, by position.
    private let facts: [CommitFacts]

    /// The fixes of the family `lineage` descends through; `facts` are
    /// every commit's, newest first.
    init(lineage: Lineage, facts: [CommitFacts]) {
        self.lineage = lineage
        self.facts = facts
        // What the branch that added it did next was still writing it.
        let origin = lineage.birth.flatMap { facts[$0].merge }
        all = lineage.changes.filter { position in
            let own = facts[position]
            return own.isFix && position != lineage.birth
                && (own.saysFix || own.merge == nil || own.merge != origin)
        }
        var taken = Set(all.filter { facts[$0].saysFix }.compactMap { facts[$0].merge })
        counted = all.filter { position in
            guard facts[position].saysFix == false, let merge = facts[position].merge else {
                return true
            }
            return taken.insert(merge).inserted
        }
    }

    /// How many of the pieces of work with a counted fix at `start` or
    /// later change lines that another wrote within `span` seconds. The
    /// commits one merge brought in are one piece, and any other is its own.
    func repeated(since start: Int, within span: Int) -> Int {
        let recent = Set(counted.filter { facts[$0].time >= start }.map(work(of:)))
        var repeated: Set<Work> = []
        for (offset, position) in all.enumerated() {
            let piece = work(of: position)
            if recent.contains(piece), repeated.contains(piece) == false,
               all[(offset + 1)...].contains(where: { earlier in
                   work(of: earlier) != piece && revises(position, earlier, within: span)
               }) {
                repeated.insert(piece)
            }
        }
        return repeated.count
    }

    /// Whether the commit at `position` changes lines the one at `earlier`
    /// wrote, at most `span` seconds apart.
    private func revises(_ position: Int, _ earlier: Int, within span: Int) -> Bool {
        // Concurrent branches are walked in turn, not by time.
        guard abs(facts[position].time - facts[earlier].time) <= span,
              let lines = lineage.lines[position], let before = lineage.lines[earlier] else {
            return false
        }
        return lines.revises(before)
    }

    /// What stands for the piece of work the commit at `position` is part
    /// of: the merge that brought it in, or itself.
    private func work(of position: Int) -> Work {
        facts[position].merge.map(Work.merge) ?? .commit(position)
    }
}
