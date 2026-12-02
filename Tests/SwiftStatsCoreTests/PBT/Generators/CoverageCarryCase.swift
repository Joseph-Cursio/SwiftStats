//
//  CoverageCarryCase.swift
//  SwiftStatsCoreTests
//
//  One input of the coverage carry model (design §5.1): the tree both
//  scans saw and three to six distinct perturbations of the coverage
//  catalogue, in the order they are applied, read from a `CarryDraw`. The
//  classes its tally counts say which laws a case can test: the ignored
//  perturbations among its own (carried, then carried again: monotonicity
//  and the fixed point), several compared ones (order), a state check
//  failing with a key check, a held key failing with an added one, the
//  held-side command, H holding no coverage of a record S edits, and S's
//  own coverage run skipped as asked for (the notice of a skip).
//

import Testing

/// A tree and a set of coverage carry perturbations.
struct CoverageCarryCase: Sendable, CustomTestStringConvertible {
    /// The class of a case holding an ignored perturbation.
    static let someIgnored = "an ignored perturbation"
    /// The class of a case holding only ignored perturbations.
    static let onlyIgnored = "only ignored perturbations"
    /// The class of a case whose perturbations fail two checks or more.
    static let severalCompared = "several checks failing"
    /// The class of a case failing a state check and a key check.
    static let stateAndKey = "a state check and a key check failing"
    /// The class of a case failing a held key's check and the added key's.
    static let heldAndAdded = "a held key and an added key failing"
    /// The class of a case holding the held-side command.
    static let heldSide = "a held-side command"
    /// The class of a case removing H's coverage row of a record S edits.
    static let unheldEdited = "H holding no coverage of a record S edits"
    /// The class of a case whose S's own coverage run ends skipped as
    /// asked for, so the carry's notice says it was skipped.
    static let askedSkip = "S's own coverage run asked for and skipped"
    /// The classes the property requires to fire.
    static let required = [someIgnored, severalCompared, stateAndKey, heldAndAdded, heldSide, askedSkip]

    /// The tree both scans saw.
    let tree: CoverageCarryBase.Tree
    /// The perturbations, distinct, in the order they are applied.
    let perturbations: [CarryGen.CoveragePerturbation]

    /// The tree and the perturbations, by name.
    var testDescription: String {
        "\(tree) tree, \(perturbations.map(\.testDescription).joined(separator: ", "))"
    }

    /// Whether a held-side command and a perturbation of S edit one record.
    var editsUnheld: Bool {
        let held = Set(perturbations.filter(\.isHeldSide).compactMap(\.target))
        return perturbations.contains { $0.isHeldSide == false && $0.target.map(held.contains) == true }
    }

    /// The case `draw` reads: its base among the trees, its picks among the
    /// catalogue.
    init(draw: CarryDraw) {
        let trees = CoverageCarryBase.Tree.allCases
        let catalogue = CarryGen.CoveragePerturbation.allCases
        self.init(
            tree: trees[draw.base(among: trees.count)],
            perturbations: draw.indices(among: catalogue.count).map { catalogue[$0] }
        )
    }

    /// The case of `tree` and `perturbations`.
    init(tree: CoverageCarryBase.Tree, perturbations: [CarryGen.CoveragePerturbation]) {
        self.tree = tree
        self.perturbations = perturbations
    }

    /// The perturbations' effects on `base`, each applied with the others.
    func effects(in base: CoverageCarryBase) -> [CarryEffect] {
        perturbations.flatMap { $0.effects(in: base, among: perturbations) }
    }

    /// The perturbations `base`'s carry ignores, each applied with the
    /// others, in order.
    func ignored(in base: CoverageCarryBase) -> [CarryGen.CoveragePerturbation] {
        perturbations.filter { $0.effects(in: base, among: perturbations).isEmpty }
    }

    /// The classes the case falls in on `base`.
    func labels(in base: CoverageCarryBase) -> [String] {
        let effects = effects(in: base)
        let ranks = Set(effects.map(\.rank))
        let ignored = ignored(in: base)
        let state = ranks.contains { $0 < CarryGen.heldKeyCheck }
        let keys = ranks.contains { $0 >= CarryGen.heldKeyCheck }
        let classes: [(String, Bool)] = [
            (Self.someIgnored, ignored.isEmpty == false),
            (Self.onlyIgnored, ignored.count == perturbations.count),
            (Self.severalCompared, effects.count > 1),
            (Self.stateAndKey, state && keys),
            (Self.heldAndAdded, ranks.isSuperset(of: [CarryGen.heldKeyCheck, CarryGen.addedKeyCheck])),
            (Self.heldSide, perturbations.contains(where: \.isHeldSide)),
            (Self.unheldEdited, editsUnheld),
            (Self.askedSkip, perturbations.contains(.ownRunSkipped) && perturbations.contains(.ownRunFailed) == false)
        ]
        return classes.filter(\.1).map(\.0)
    }
}
