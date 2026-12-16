//
//  CloneFolding.swift
//  SwiftStatsCore
//
//  Folding nested clone classes (PRD §8), shared by the clone signals:
//  divergent clones, clone hotspot and uneven clone testing. A class that
//  another one holds folds into one maximal class, so one finding is listed
//  once. Clone hotspot folds every class in its pool, before ranking; the
//  others fold the classes they list. What "holds" means is the signal's;
//  it must be transitive. Classes holding each other stand as one: the most
//  specific class (subtree, sequence, near-miss), then the larger mass,
//  then the lowest ordinal. A class held by several maximal ones that don't
//  hold each other folds into the one with the largest mass, then the
//  stronger kind (exact, renamed, sequence, near-miss), then the lowest
//  ordinal.
//

/// Folds nested clone classes into the classes holding them.
enum CloneFolding {
    /// The members of `members` that no other holds, each with the
    /// ordinals of the members folded into it, sorted, in ordinal order.
    /// `cloneClass` gives a member's class; `holds(lhs, rhs)` says whether
    /// `lhs` holds all of `rhs`.
    static func folded<Member>(
        _ members: [Member],
        cloneClass: (Member) -> CloneClass,
        holds: (Member, Member) -> Bool
    ) -> [(member: Member, folded: [Int])] {
        let ordered = members.sorted { cloneClass($0).ordinal < cloneClass($1).ordinal }
        // Members holding each other: the most specific, then largest, stands for them.
        // Here and in choosing a holder below, "larger mass first" swaps the
        // masses between the tuples rather than negating them, so it orders
        // every mass the detector can write, `Int.min` included, where a
        // negation would trap.
        var groups: [[Member]] = []
        for member in ordered {
            if let index = groups.firstIndex(where: { holds($0[0], member) && holds(member, $0[0]) }) {
                groups[index].append(member)
            } else {
                groups.append([member])
            }
        }
        var foldedInto: [Int: [Int]] = [:]
        let representatives = groups.compactMap { group -> Member? in
            let standing = group.min { lhs, rhs in
                let (left, right) = (cloneClass(lhs), cloneClass(rhs))
                return (left.pass.specificity, right.mass, left.ordinal)
                    < (right.pass.specificity, left.mass, right.ordinal)
            }
            if let standing {
                let ordinal = cloneClass(standing).ordinal
                foldedInto[ordinal, default: []] += group.map { cloneClass($0).ordinal }.filter { $0 != ordinal }
            }
            return standing
        }
        func strictlyHolds(_ lhs: Member, _ rhs: Member) -> Bool {
            holds(lhs, rhs) && holds(rhs, lhs) == false
        }
        let maximal = representatives.filter { candidate in
            representatives.contains { strictlyHolds($0, candidate) } == false
        }
        let maximalOrdinals = Set(maximal.map { cloneClass($0).ordinal })
        let held = representatives.filter { maximalOrdinals.contains(cloneClass($0).ordinal) == false }
        for representative in held {
            let holder = maximal.filter { strictlyHolds($0, representative) }.min { lhs, rhs in
                let (left, right) = (cloneClass(lhs), cloneClass(rhs))
                return (right.mass, kindRank(left), left.ordinal) < (left.mass, kindRank(right), right.ordinal)
            }
            guard let holder else {
                continue
            }
            let ordinal = cloneClass(representative).ordinal
            foldedInto[cloneClass(holder).ordinal, default: []] += [ordinal] + (foldedInto[ordinal] ?? [])
        }
        // Groups follow their lowest ordinal, but the class standing for one
        // may come later than the next group's, so sort as the doc says.
        return maximal
            .sorted { cloneClass($0).ordinal < cloneClass($1).ordinal }
            .map { ($0, (foldedInto[cloneClass($0).ordinal] ?? []).sorted()) }
    }

    /// Where `cloneClass`'s kind sorts among the strongest claims.
    private static func kindRank(_ cloneClass: CloneClass) -> Int {
        CloneKind(pass: cloneClass.pass, exact: cloneClass.exact).rank
    }
}
