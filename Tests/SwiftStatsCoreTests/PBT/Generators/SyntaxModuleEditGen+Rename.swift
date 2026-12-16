//
//  SyntaxModuleEditGen+Rename.swift
//  SwiftStatsCoreTests
//
//  The rename edit (design-v2 §4.2's `SyntaxModuleEditGen` row, the R2.6
//  card): an injective rename of a draft's held slots, and sometimes of
//  one target with its C99 name, written beside it by hand, never
//  computed. The draft stays as drawn; the rename is a `SyntaxModuleNames`
//  table. Two sub-branches, each drawn on its own: "a simple name under
//  two parents" gives two nested slots of one target, under different
//  parents and neither inside the other, one fresh name; "a name
//  re-spelled in NFD" spells another held slot's name in NFC before the
//  edit and in NFD after it, so its identity is one under NFC (surface
//  J11). Then each other held slot is renamed, or not, from a pool of
//  names some of which the vetting refuses
//  (`SyntaxModuleEditGen.refusal(of:modules:taken:)`): a refused slot
//  keeps its name, and a refused target rename leaves the targets as they
//  are. A slot's standard name stays taken whether or not the slot is
//  renamed, so a slot keeping it never collides. A slot named like a
//  platform type (a `Shadow`'s, `Bool`) keeps its name: a reference that
//  doesn't reach it (from another target, or from another file when it is
//  `private`) names the platform type by that name, and would name an
//  unknown external type by any other (`keepsName(_:)`).
//

import PropertyBased

extension SyntaxModuleEditGen {
    /// A rename's decisions, drawn up front.
    struct RenameDraw: Sendable {
        /// Whether each slot, by place, is renamed from the pool.
        let renamed: [Bool]
        /// Each slot's name in `slotNames`, by place.
        let candidates: [Int]
        /// The target rename: whether, which target, and which name of
        /// `targetNames`.
        let target: Pick
        /// The "simple name under two parents" sub-branch: whether, which
        /// pair, and which name of `sharedNames`.
        var shared: Pick
        /// The "name re-spelled in NFD" sub-branch: whether, which held
        /// slot, and which name of `nfdNames`.
        let nfd: Pick
        /// The NFD sub-branch's partner (`giveApart`): whether, and which
        /// sibling.
        var apart: Pick = .unfired
        /// The reordering step (`steerReorder`): whether, which member and
        /// name among those that swap two cycles of one size.
        var reorder: Pick = .unfired
    }

    /// One drawn choice: whether it fires, what it picks and which name.
    struct Pick: Sendable {
        /// A choice that doesn't fire, as a hand-built draw takes.
        static let unfired = Self(fires: false, pick: 0, name: 0)

        /// Whether it fires.
        let fires: Bool
        /// Picks among the eligible, modulo their count.
        let pick: Int
        /// Picks a name, modulo its list's count.
        let name: Int
    }

    /// The names a rename has given so far, and its labels.
    struct Renaming {
        /// The package's module names, old and new.
        let modules: Set<String>
        /// The names held: every held slot's standard name, and each name
        /// given.
        private(set) var taken: [String]
        /// The names given, by place, as the edited package spells them.
        private(set) var slots: [Int: String] = [:]
        /// The names the package spells before the edit, by place, where
        /// not its standard ones.
        private(set) var before: [Int: String] = [:]
        /// The classes so far.
        var labels: Set<String>

        /// A rename of a package of `modules` holding `taken`, nothing
        /// given yet, with the classes `labels` so far.
        init(modules: Set<String>, taken: [String], labels: Set<String>) {
            self.modules = modules
            self.taken = taken
            self.labels = labels
        }

        /// Gives `name` to the slots at `places`, spelled `spelledBefore`
        /// before the edit when not nil, and counts `label`; or, when the
        /// vetting refuses it, counts `refused` and the reason.
        mutating func give(
            _ name: String,
            to places: [Int],
            spelledBefore: String?,
            label: String,
            refused: String
        ) {
            if let refusal = SyntaxModuleEditGen.refusal(of: name, modules: modules, taken: taken) {
                labels.insert(refused + refusal.rawValue)
                return
            }
            places.forEach { slots[$0] = name }
            places.forEach { before[$0] = spelledBefore }
            taken.append(name)
            labels.insert(label)
        }
    }

    /// The names a slot is renamed from: fresh names (one, `Caf\u{E9}`, in
    /// NFC like an NFD branch's name before the edit), and names the
    /// vetting refuses, which keep their slot's name: keywords, names the
    /// text spells, module names, platform types, and standard slot names,
    /// refused when their slot is held (given to another slot when not).
    static let slotNames = [
        "Node", "Leaf", "Box", "Item", "Edge", "Root", "Tree", "Pair", "Hub", "Link", "Cell", "Grid", "Tile", "Knot",
        "Gear", "Lens", "Mesh", "Wing", "Zf", "Caf\u{E9}",
        "Type", "Self", "Protocol", "Any",
        "Int", "Bool", "Local0", "Inner1", "Alias2",
        "Foundation", "Alpha", "gamma_kit",
        "Data", "Result", "View",
        "A1", "B2", "G0"
    ]
    /// The names the "simple name under two parents" sub-branch gives.
    static let sharedNames = ["Core", "Part", "Spot"]
    /// The names the "name re-spelled in NFD" sub-branch gives, written by
    /// hand in both forms: before the edit in NFC, after it in NFD, a
    /// letter then a combining mark.
    static let nfdNames = [
        (nfc: "Caf\u{E9}", nfd: "Cafe\u{301}"), (nfc: "Z\u{E9}ro", nfd: "Ze\u{301}ro"),
        (nfc: "Ol\u{E9}", nfd: "Ole\u{301}"), (nfc: "Na\u{EF}ve", nfd: "Nai\u{308}ve")
    ]
    /// A target's new name and C99 name, written by hand as SwiftPM
    /// derives it: fresh names, one dashed, and names the vetting refuses
    /// (another target's, one folding to another's folder on a
    /// case-insensitive disk, a module's, a slot's).
    static let targetNames = [
        (name: "Omega", c99Name: "Omega"), (name: "delta-core", c99Name: "delta_core"),
        (name: "Node", c99Name: "Node"), (name: "Beta", c99Name: "Beta"), (name: "alpha", c99Name: "alpha"),
        (name: "Foundation", c99Name: "Foundation"), (name: "B0", c99Name: "B0")
    ]

    /// How often a held slot is renamed from the pool.
    static let slotRenameRate: Float = 0.6
    /// How often one target is renamed.
    static let targetRenameRate: Float = 0.4
    /// How often the "simple name under two parents" sub-branch fires. A
    /// draft holds two nested slots of one target under different parents,
    /// neither named like a platform type, in only about a quarter, so
    /// design-v2's 0.25 gave the label in 65 of the census' 1,000 renames
    /// and 0.75 in 188; R2.6 needs at least 194, D14's count for its 100
    /// runs with a 1.5× margin: 212 at 0.85 on drafts as drawn. Its pair is
    /// one whose extensions the block shows when the draft holds one, else
    /// an extended one, which gave "a shared name on a type whose extension
    /// the block shows" in 30 and "a shared name on an extended type" in
    /// 79: no weight reaches 194 for either on drafts as drawn, so a
    /// draft is sometimes chosen for a pair, which fires this sub-branch
    /// (`renameDrafts`): 414, 234 and 306 of the census' renames.
    static let sharedRate: Float = 0.85
    /// How often the "name re-spelled in NFD" sub-branch fires:
    /// design-v2's 0.25 gave the label in 228 of the census' 1,000
    /// renames, over R2.6's 194, but its partner (`giveApart`), which
    /// gives R2.6's planted NFC order its antecedent, "two identities
    /// ordered apart by NFC", in 157: 0.4 gives 379 and 270.
    static let nfdRate: Float = 0.4
    /// The range a `Pick`'s pick is drawn from: more than any eligible
    /// count.
    static let picks = 0...59

    /// The target rename's choice.
    static let targetPick = zip(
        Gen.bool(targetRenameRate),
        Gen<Int>.value(in: picks),
        Gen<Int>.value(in: 0..<targetNames.count)
    )
    .map { fires, pick, name in
        Pick(fires: fires, pick: pick, name: name)
    }
    /// The "simple name under two parents" sub-branch's choice.
    static let sharedPick = zip(
        Gen.bool(sharedRate),
        Gen<Int>.value(in: picks),
        Gen<Int>.value(in: 0..<sharedNames.count)
    )
    .map { fires, pick, name in
        Pick(fires: fires, pick: pick, name: name)
    }
    /// The "name re-spelled in NFD" sub-branch's choice.
    static let nfdPick = zip(
        Gen.bool(nfdRate),
        Gen<Int>.value(in: picks),
        Gen<Int>.value(in: 0..<nfdNames.count)
    )
    .map { fires, pick, name in
        Pick(fires: fires, pick: pick, name: name)
    }
    /// A rename's decisions.
    static let renameDraw = zip(
        Gen.bool(slotRenameRate).array(of: SyntaxModuleGen.poolSize),
        Gen<Int>.value(in: 0..<slotNames.count).array(of: SyntaxModuleGen.poolSize),
        targetPick,
        sharedPick,
        zip(nfdPick, apartPick),
        reorderPick
    )
    .map { renamed, candidates, target, shared, nfd, reorder in
        RenameDraw(
            renamed: renamed,
            candidates: candidates,
            target: target,
            shared: shared,
            nfd: nfd.0,
            apart: nfd.1,
            reorder: reorder
        )
    }

    /// A drafted package, sometimes chosen for a class R2.6 needs
    /// (`renameDrafts`), and a rename of it; one chosen for a shared pair
    /// fires the two-parents sub-branch.
    static let renamed = zip(renameDrafts, renameDraw).map { aimed, draw in
        let fired = aimed.aim == .sharedPair ? draw.firingShared : draw
        let edit = rename(aimed.draft, fired)
        return SyntaxModuleEdit(
            draft: edit.draft,
            before: edit.before,
            edited: edit.edited,
            names: edit.names,
            labels: Set(edit.labels).union(aimed.labels).sorted()
        )
    }

    /// `draft` and the rename `draw` decides, vetted.
    static func rename(_ draft: SyntaxModuleDraft, _ draw: RenameDraw) -> SyntaxModuleEdit {
        let held = draft.resolved
        var labels: Set<String> = []
        let standard = SyntaxModuleNames.standard
        var targets = standard.targets
        var c99Names = standard.c99Names
        if draw.target.fires {
            let place = draw.target.pick % draft.targetCount
            let given = targetNames[draw.target.name % targetNames.count]
            if let refused = targetRefusal(given, at: place, held: held) {
                labels.insert(targetRefused + refused)
            } else {
                targets[place] = given.name
                c99Names[place] = given.c99Name
                labels.insert(targetRenamed)
                if given.name != given.c99Name {
                    labels.insert(c99Differs)
                }
            }
        }
        var renaming = Renaming(
            modules: Set(standard.targets + standard.c99Names + targets + c99Names),
            taken: held.values.map(\.name),
            labels: labels
        )
        giveSubBranches(draw, draft: draft, held: held, to: &renaming)
        let fixed = Set(renaming.slots.keys)
        for place in held.keys.sorted() where renaming.slots[place] == nil && draw.renamed[place] {
            if renamable(place, held: held) == false {
                renaming.labels.insert(slotRefused + platformNamed)
                continue
            }
            let label = held[place]?.parent == nil ? slotRenamed : nestedRenamed
            let name = slotNames[draw.candidates[place] % slotNames.count]
            renaming.give(name, to: [place], spelledBefore: nil, label: label, refused: slotRefused)
        }
        let tables = SyntaxModuleNames(targets: targets, c99Names: c99Names, slots: [:])
        steerReorder(draw.reorder, draft: draft, tables: tables, fixed: fixed, renaming: &renaming)
        let before = SyntaxModuleNames(targets: standard.targets, c99Names: standard.c99Names, slots: renaming.before)
        let names = SyntaxModuleNames(targets: targets, c99Names: c99Names, slots: renaming.slots)
        let found = renaming.labels.union(renameLabels(draft, before: before, after: names))
        return SyntaxModuleEdit(draft: draft, before: before, edited: draft, names: names, labels: found.sorted())
    }

    /// Gives the names the two sub-branches of `draw` decide, as fired, to
    /// the slots of `held`, `draft`'s, they pick: first one name to a pair
    /// under two parents, preferring a pair both of whose extensions the
    /// block shows, then one of whose does
    /// (`showsExtension(_:held:edges:)`), then one with an extension at
    /// all (`isExtended(_:in:held:kept:)`), so R2.6's planted join of
    /// extension facts by last path component has its antecedent as often
    /// as the drafts allow, then a name re-spelled in NFD to another slot;
    /// never to a slot named like a platform type (`keepsName(_:)`).
    static func giveSubBranches(
        _ draw: RenameDraw,
        draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved],
        to renaming: inout Renaming
    ) {
        if draw.shared.fires {
            let pairs = sharedPairs(held).filter { renamable($0.first, held: held) && renamable($0.second, held: held) }
            let kept = draft.keptReferences.map(\.reference)
            let edges = draft.edgeReferences.map(\.reference)
            let shown = { (place: Int) in showsExtension(place, held: held, edges: edges) }
            let tiers = [
                pairs.filter { shown($0.first) && shown($0.second) },
                pairs.filter { shown($0.first) || shown($0.second) },
                pairs.filter { pair in
                    [pair.first, pair.second].contains { isExtended($0, in: draft, held: held, kept: kept) }
                },
                pairs
            ]
            let eligible = tiers.first { $0.isEmpty == false } ?? []
            if eligible.isEmpty {
                renaming.labels.insert(sharedRefused + noPair)
            } else {
                let pair = eligible[draw.shared.pick % eligible.count]
                let name = sharedNames[draw.shared.name % sharedNames.count]
                renaming.give(
                    name,
                    to: [pair.first, pair.second],
                    spelledBefore: nil,
                    label: sharedName,
                    refused: sharedRefused
                )
            }
        }
        if draw.nfd.fires {
            let open = held.keys.sorted().filter { renaming.slots[$0] == nil && renamable($0, held: held) }
            if open.isEmpty {
                renaming.labels.insert(nfdRefused + noType)
            } else {
                let name = nfdNames[draw.nfd.name % nfdNames.count]
                let place = open[draw.nfd.pick % open.count]
                renaming.give(name.nfd, to: [place], spelledBefore: name.nfc, label: nfdName, refused: nfdRefused)
                if renaming.slots[place] == name.nfd {
                    giveApart(draw.apart, index: draw.nfd.name, beside: place, held: held, to: &renaming)
                }
            }
        }
    }

    /// Whether the slot at `place` is held and not named like a platform
    /// type (`keepsName(_:)`), so a rename may give it a name.
    static func renamable(_ place: Int, held: [Int: SyntaxModuleDraft.Resolved]) -> Bool {
        held[place].map { keepsName($0.name) == false } ?? false
    }

    /// Why the target at `place` may not take `given`'s name and C99 name,
    /// given the held slots: nil when it may. Another target's name or C99
    /// name refuses it when equal ignoring case, since a target's folder
    /// is its name and a Mac's disk folds case; so does either name the
    /// slot vetting refuses as a keyword, a name the text spells, an
    /// imported module's or a platform type's (`refusal(of:modules:taken:)`),
    /// or a held type's.
    static func targetRefusal(
        _ given: (name: String, c99Name: String),
        at place: Int,
        held: [Int: SyntaxModuleDraft.Resolved]
    ) -> String? {
        let standard = SyntaxModuleNames.standard
        let others = standard.targets.indices
            .filter { $0 != place }
            .flatMap { [standard.targets[$0], standard.c99Names[$0]] }
        let folds = { (name: String) in others.contains { $0.lowercased() == name.lowercased() } }
        if given.name == standard.targets[place] {
            return ownName
        }
        if folds(given.name) || folds(given.c99Name) {
            return otherTarget
        }
        let hazards = [given.name, given.c99Name].compactMap { refusal(of: $0, modules: importedModules, taken: []) }
        if let hazard = hazards.first {
            return hazard.rawValue
        }
        if held.values.contains(where: { $0.name == given.name || $0.name == given.c99Name }) {
            return typeName
        }
        return nil
    }

    /// The pairs of held nested slots of one target, by place, under
    /// different parents, neither inside the other.
    static func sharedPairs(_ held: [Int: SyntaxModuleDraft.Resolved]) -> [(first: Int, second: Int)] {
        let nested = held.values.filter { $0.parent != nil }.sorted { $0.place < $1.place }
        let inside = { (inner: SyntaxModuleDraft.Resolved, outer: SyntaxModuleDraft.Resolved) in
            sequence(first: inner) { $0.parent.flatMap { held[$0] } }.contains { $0.place == outer.place }
        }
        return nested.indices.flatMap { first in
            nested.indices.dropFirst(first + 1).compactMap { second -> (first: Int, second: Int)? in
                let one = nested[first]
                let other = nested[second]
                let apart = one.parent != other.parent && inside(one, other) == false && inside(other, one) == false
                return one.target == other.target && apart ? (one.place, other.place) : nil
            }
        }
    }
}
