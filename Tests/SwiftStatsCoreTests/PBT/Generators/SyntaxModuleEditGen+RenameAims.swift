//
//  SyntaxModuleEditGen+RenameAims.swift
//  SwiftStatsCoreTests
//
//  The drafts a rename is made on (design-v2 §4.2's `SyntaxModuleEditGen`
//  row, the R2.6 card's planted defects): a draft as
//  `SyntaxModuleGen.drafted` draws it, or one chosen for a class R2.6's
//  planted defects need and the drafts hold too rarely, each the first of
//  several drafted ones that holds it. Aimed at two cycles of one size
//  (where a rename can swap two cycles' numbers), the first holding two
//  with members in one target, else the first holding two;
//  aimed at a shared pair (where a join of extension facts by last path
//  component shows), the first holding two nested types of one target
//  under different parents, with an extension member added to each of the
//  first such pair whose extension the block wouldn't show, naming a type
//  of another family it gives an edge to, so the two-parents sub-branch,
//  which then fires, names two types whose extensions the block shows.
//  When none of the drafts holds the class, the first is taken as drawn.
//  `SyntaxModuleGen.drafted` itself is unchanged, so its census doesn't
//  move.
//

import PropertyBased

extension SyntaxModuleEditGen {
    /// What a rename's draft is chosen for.
    enum RenameAim: Sendable {
        /// Nothing: the first draft as drawn.
        case asDrawn
        /// Two cycles of one size.
        case sameSizeCycles
        /// Two nested types of one target under different parents, each
        /// with an extension the block shows.
        case sharedPair
    }

    /// A rename's draft, what it was chosen for, and the classes the
    /// choice produced.
    struct AimedDraft: Sendable {
        /// The draft.
        let draft: SyntaxModuleDraft
        /// What it was chosen for.
        let aim: RenameAim
        /// The classes the choice produced.
        let labels: Set<String>
    }

    /// When a draft is chosen for two cycles of one size and one holds
    /// them.
    static let aimedCycles = "a draft chosen for two cycles of one size"
    /// When a draft is chosen for a shared pair and one holds a pair.
    static let aimedPair = "a draft chosen for a pair under two parents"
    /// When the chosen pair needed an extension member added.
    static let memberAdded = "an extension member added to a pair under two parents"
    /// When none of the drafts holds the class aimed at.
    static let aimMissed = "an aimed draft not found"

    /// How many drafts an aimed rename chooses from. Two cycles of one
    /// size are in about one draft in ten (`SyntaxModuleEditGenTests`), so
    /// sixteen hold them about four times in five.
    static let aimedDraws = 16
    /// How often a rename's draft is chosen for two cycles of one size.
    static let cyclesAimRate: Float = 0.45
    /// How often a rename's draft not chosen for cycles is chosen for a
    /// shared pair.
    static let pairAimRate: Float = 0.45

    /// The drafts renames are made on.
    static let renameDrafts = zip(
        Gen.bool(cyclesAimRate),
        Gen.bool(pairAimRate),
        SyntaxModuleGen.drafted,
        SyntaxModuleGen.drafted.array(of: aimedDraws - 1)
    )
    .map { cycles, pair, first, rest in
        aimed(first, rest, aim: cycles ? .sameSizeCycles : pair ? .sharedPair : .asDrawn)
    }

    /// The first of `first` and `rest` holding what `aim` aims at,
    /// prepared for it, else `first` as drawn.
    static func aimed(_ first: SyntaxModuleDraft, _ rest: [SyntaxModuleDraft], aim: RenameAim) -> AimedDraft {
        let drafts = [first] + rest
        switch aim {
        case .asDrawn:
            return AimedDraft(draft: first, aim: .asDrawn, labels: [])
        case .sameSizeCycles:
            let holding = drafts.first(where: holdsCyclesSharingATarget) ?? drafts.first { draft in
                let sizes = draft.edgeCycles.map(\.count)
                return Set(sizes).count < sizes.count
            }
            return holding.map { AimedDraft(draft: $0, aim: aim, labels: [aimedCycles]) }
                ?? AimedDraft(draft: first, aim: aim, labels: [aimMissed])
        case .sharedPair:
            for draft in drafts {
                let held = draft.resolved
                let pairs = sharedPairs(held).filter { pair in
                    renamable(pair.first, held: held) && renamable(pair.second, held: held)
                }
                if let pair = pairs.first {
                    return withMembers(draft, pair: pair)
                }
            }
            return AimedDraft(draft: first, aim: aim, labels: [aimMissed])
        }
    }

    /// Whether `draft` holds two cycles of one size with members in one
    /// target, which the reordering step (`steerReorder`) can swap with an
    /// early name in that target: cycles in different targets keep their
    /// targets' order whatever their types are named.
    static func holdsCyclesSharingATarget(_ draft: SyntaxModuleDraft) -> Bool {
        let held = draft.resolved
        let cycles = draft.edgeCycles.map { cycle in
            (size: cycle.count, targets: Set(cycle.compactMap { held[$0]?.target }))
        }
        return cycles.indices.contains { one in
            cycles.indices.dropFirst(one + 1).contains { other in
                cycles[one].size == cycles[other].size
                    && cycles[one].targets.isDisjoint(with: cycles[other].targets) == false
            }
        }
    }

    /// `draft` with an extension member added to each type of `pair`
    /// whose extension the block wouldn't show, naming the first held
    /// type of another family of its target the member gives an edge to.
    static func withMembers(_ draft: SyntaxModuleDraft, pair: (first: Int, second: Int)) -> AimedDraft {
        let held = draft.resolved
        var edited = draft
        var labels: Set<String> = [aimedPair]
        for place in [pair.first, pair.second] {
            let edges = edited.edgeReferences.map(\.reference)
            guard showsExtension(place, held: held, edges: edges) == false else {
                continue
            }
            let index = edited.references.count
            let added = held.keys.sorted().lazy
                .map { SyntaxModuleDraft.Reference(source: place, target: $0, form: .extensionMember) }
                .first { edited.givesEdge($0, index: index, held: held) }
            if let added {
                edited = edited.adding([added])
                labels.insert(memberAdded)
            }
        }
        return AimedDraft(draft: edited, aim: .sharedPair, labels: labels)
    }
}

extension SyntaxModuleEditGen.RenameDraw {
    /// The draw with the "simple name under two parents" sub-branch fired,
    /// its picks kept, for a draft chosen for a shared pair.
    var firingShared: Self {
        var fired = self
        fired.shared = SyntaxModuleEditGen.Pick(fires: true, pick: shared.pick, name: shared.name)
        return fired
    }
}
