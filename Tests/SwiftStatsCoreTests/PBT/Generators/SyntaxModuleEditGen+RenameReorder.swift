//
//  SyntaxModuleEditGen+RenameReorder.swift
//  SwiftStatsCoreTests
//
//  The rename's last step, for R2.6's planted cycle numbers kept from the
//  old names (design-v2 §6's R2.6 card): when it fires on a draft holding
//  two cycles of one size that the rename so far leaves in their order,
//  one member of such a cycle, not named by a sub-branch (a name from the
//  pool it took is replaced), takes a name that swaps them (`reorders(_:old:new:)`): an early name, sorting before the
//  target's standard ones, or a late one, after them. Every candidate
//  pair of member and name is tried and vetted; the draw picks among
//  those that swap. A rename whose drafts hold two cycles of one size
//  reorders them by chance only rarely (12 of the census' 1,000 as
//  drafted), since its names are drawn without regard to the cycles.
//

import PropertyBased

extension SyntaxModuleEditGen {
    /// When the last step gives a cycle's member a name that reorders two
    /// cycles of one size.
    static let reorderGiven = "a cycle member renamed to reorder two cycles of one size"
    /// A refused reordering step's prefix, before the reason.
    static let reorderRefused = "a reordering refused: "
    /// Why the reordering step can't fire: the draft holds no two cycles
    /// of one size.
    static let noCycles = "no two cycles of one size"
    /// Why the reordering step can't fire: no member a sub-branch leaves
    /// takes a name that swaps two cycles.
    static let noSwap = "no name swaps two cycles"

    /// The names the reordering step tries: early ones, sorting before
    /// every target's standard names (`A0`, `B0`, `G0`), and late ones.
    static let reorderNames = ["A", "B", "G", "Zy", "Zz"]
    /// How often the reordering step fires.
    static let reorderRate: Float = 0.95

    /// The reordering step's choice.
    static let reorderPick = zip(
        Gen.bool(reorderRate),
        Gen<Int>.value(in: picks),
        Gen<Int>.value(in: 0..<reorderNames.count)
    )
    .map { fires, pick, name in
        Pick(fires: fires, pick: pick, name: name)
    }

    /// Gives one name, if `pick` fires, to a member of one of `draft`'s
    /// cycles of one size not among the places the sub-branches named,
    /// `fixed`, so its first member's identity under the names `renaming`
    /// gives with `tables`' targets and C99 names orders two such cycles
    /// the other way from the names before the edit; nothing when they
    /// already do.
    static func steerReorder(
        _ pick: Pick,
        draft: SyntaxModuleDraft,
        tables: SyntaxModuleNames,
        fixed: Set<Int>,
        renaming: inout Renaming
    ) {
        guard pick.fires else {
            return
        }
        let cycles = draft.edgeCycles
        let sizes = cycles.map(\.count)
        let alike = cycles.filter { cycle in sizes.filter { $0 == cycle.count }.count > 1 }
        guard alike.isEmpty == false else {
            renaming.labels.insert(reorderRefused + noCycles)
            return
        }
        let standard = SyntaxModuleNames.standard
        let old = draft.resolved(names: SyntaxModuleNames(
            targets: standard.targets, c99Names: standard.c99Names, slots: renaming.before
        ))
        let oldIdentity = { (place: Int) in old[place].map { [standard.targets[$0.target], $0.path] } ?? [] }
        let swaps = { (slots: [Int: String]) in
            let names = SyntaxModuleNames(targets: tables.targets, c99Names: tables.c99Names, slots: slots)
            let new = draft.resolved(names: names)
            return reorders(cycles, old: oldIdentity) { place in
                new[place].map { [tables.targets[$0.target], $0.path] } ?? []
            }
        }
        guard swaps(renaming.slots) == false else {
            return
        }
        let held = draft.resolved
        let members = Set(alike.flatMap(\.self)).sorted().filter { place in
            fixed.contains(place) == false && renamable(place, held: held)
        }
        let found = swappingNames(members, renaming: renaming, swaps: swaps)
        guard found.isEmpty == false else {
            renaming.labels.insert(reorderRefused + noSwap)
            return
        }
        let chosen = found[pick.pick % found.count]
        renaming.give(chosen.name, to: [chosen.place], spelledBefore: nil, label: reorderGiven, refused: reorderRefused)
    }

    /// Each of `members` with each name of `reorderNames` the vetting
    /// passes, by `renaming`'s modules and names taken, that `swaps` the
    /// cycles given to it on top of `renaming`'s.
    static func swappingNames(
        _ members: [Int],
        renaming: Renaming,
        swaps: ([Int: String]) -> Bool
    ) -> [(place: Int, name: String)] {
        members.flatMap { place in
            reorderNames.compactMap { name -> (place: Int, name: String)? in
                guard refusal(of: name, modules: renaming.modules, taken: renaming.taken) == nil else {
                    return nil
                }
                var slots = renaming.slots
                slots[place] = name
                return swaps(slots) ? (place, name) : nil
            }
        }
    }
}
