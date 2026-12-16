//
//  EditedClass.swift
//  SwiftStatsCore
//
//  A clone class in clone hotspot's pool (PRD §8): the families its copies
//  are, and the commits that edited them, before nested classes are folded
//  into the ones holding them.
//

/// A clone class whose copies are whole functions, or cover most of one,
/// with known history.
struct EditedClass {
    /// The class.
    let cloneClass: CloneClass
    /// The first family of its first copy, which its item is about.
    let first: FunctionFamily
    /// The families of all its copies.
    let families: Set<FamilyRef>
    /// The distinct non-sweep commits in the window that edited them.
    let churn: Int

    /// Whether this class's families include all of `other`'s. Its commits
    /// then do too, so it scores at least as much.
    func holds(_ other: Self) -> Bool {
        other.families.isSubset(of: families)
    }
}
