//
//  IndexCarryCase.swift
//  SwiftStatsCoreTests
//
//  One input of the index carry model (design §5.1): the tree both scans
//  saw and three to six distinct perturbations of the index catalogue, in
//  the order they are applied, read from a `CarryDraw`. The classes its
//  tally counts say which laws a case can test: the ignored perturbations
//  among its own (carried, then carried again: monotonicity and the fixed
//  point), several compared ones (order), a state check failing with a key
//  check, two rules failing, a held key failing with an added one, two
//  fields of one key failing, a record check failing with a family check,
//  a family check with a type check, a type check with a file check, a
//  type gone or moved with a type added, the two types in files whose
//  order differs from their names', two types of one file, two types
//  added, a scanned file with a
//  file no longer scanned, two files no longer scanned, two gone families,
//  both added production keys, a held-side command, and a held-side
//  command making ignored what another perturbation of the case does.
//

import Testing

/// A tree and a set of index carry perturbations.
struct IndexCarryCase: Sendable, CustomTestStringConvertible {
    /// The class of a case holding an ignored perturbation.
    static let someIgnored = "an ignored perturbation"
    /// The class of a case holding only ignored perturbations.
    static let onlyIgnored = "only ignored perturbations"
    /// The class of a case whose perturbations fail two checks or more.
    static let severalCompared = "several checks failing"
    /// The class of a case failing a state check and a key check.
    static let stateAndKey = "a state check and a key check failing"
    /// The class of a case failing two rule checks.
    static let rulePair = "two rules failing"
    /// The class of a case failing a held key's check and an added key's.
    static let heldAndAdded = "a held key and an added key failing"
    /// The class of a case failing two fields of one held key.
    static let fieldPair = "two fields of one key failing"
    /// The class of a case failing a record check and a family check.
    static let recordAndFamily = "a record check and a family check failing"
    /// The class of a case failing a family check and a type check.
    static let familyAndType = "a family check and a type check failing"
    /// The class of a case failing a type check and a file check.
    static let typeAndFile = "a type check and a file check failing"
    /// The class of a case failing a type gone or moved and a type added.
    static let missingAndAdded = "a type gone or moved and a type added"
    /// The class of a case failing the checks of `Box` and `Alpha`, whose
    /// files' order differs from their names'.
    static let typePair = "Box and Alpha failing"
    /// The class of a case failing two types of one file, gone or over
    /// another span.
    static let typeFilePair = "two types of one file failing"
    /// The class of a case failing two types added, in files whose order
    /// differs from their names'.
    static let addedTypePair = "two types added failing"
    /// The class of a case failing a scanned file's check and a check of a
    /// file no longer scanned.
    static let filePair = "a scanned file and a file no longer scanned failing"
    /// The class of a case failing two files no longer scanned.
    static let goneFilePair = "two files no longer scanned failing"
    /// The class of a case failing two gone families.
    static let familyPair = "two gone families failing"
    /// The class of a case adding both production records.
    static let addedPair = "both added production keys failing"
    /// The class of a case holding a held-side command.
    static let heldSide = "a held-side command"
    /// The class of a case whose held-side command makes ignored what
    /// another of its perturbations does.
    static let unheldEdited = "a held-side command emptying another perturbation"
    /// The classes the property requires to fire.
    static let required = [someIgnored, severalCompared, stateAndKey, heldAndAdded, recordAndFamily, heldSide]

    /// The tree both scans saw.
    let tree: IndexCarryBase.Tree
    /// The perturbations, distinct, in the order they are applied.
    let perturbations: [CarryGen.IndexPerturbation]

    /// The tree and the perturbations, by name.
    var testDescription: String {
        "\(tree) tree, \(perturbations.map(\.testDescription).joined(separator: ", "))"
    }

    /// The case `draw` reads: its base among the trees, its picks among the
    /// catalogue.
    init(draw: CarryDraw) {
        let trees = IndexCarryBase.Tree.allCases
        let catalogue = CarryGen.IndexPerturbation.allCases
        self.init(
            tree: trees[draw.base(among: trees.count)],
            perturbations: draw.indices(among: catalogue.count).map { catalogue[$0] }
        )
    }

    /// The case of `tree` and `perturbations`.
    init(tree: IndexCarryBase.Tree, perturbations: [CarryGen.IndexPerturbation]) {
        self.tree = tree
        self.perturbations = perturbations
    }

    /// The perturbations' effects on `base`, each applied with the others.
    func effects(in base: IndexCarryBase) -> [CarryEffect] {
        perturbations.flatMap { $0.effects(in: base, among: perturbations) }
    }

    /// The perturbations `base`'s carry ignores, each applied with the
    /// others, in order.
    func ignored(in base: IndexCarryBase) -> [CarryGen.IndexPerturbation] {
        perturbations.filter { $0.effects(in: base, among: perturbations).isEmpty }
    }

    /// Whether a held-side command makes ignored another perturbation of
    /// the case, compared on its own.
    func editsUnheld(in base: IndexCarryBase) -> Bool {
        perturbations.contains { edit in
            edit.isHeldSide == false && edit.effects(in: base, among: [edit]).isEmpty == false
                && edit.effects(in: base, among: perturbations).isEmpty
        }
    }

    /// The classes the case falls in on `base`.
    func labels(in base: IndexCarryBase) -> [String] {
        typealias Check = CarryGen.IndexCheck
        let each = perturbations.map { $0.effects(in: base, among: perturbations) }
        let effects = each.flatMap(\.self)
        let ranks = Set(effects.map(\.rank))
        let has = { (checks: [Check]) in checks.contains { ranks.contains($0.rawValue) } }
        let rules = ranks.filter { (Check.buildMap.rawValue...Check.peripheryMap.rawValue).contains($0) }
        let keys = Dictionary(grouping: effects.filter { $0.rank == Check.heldKey.rawValue }) { $0.key ?? "" }
        let missing = Dictionary(grouping: effects.filter { $0.rank == Check.typeMissing.rawValue }) { $0.key ?? "" }
        let named = Set(effects.compactMap(\.key))
        let several = { (check: Check) in effects.count { $0.rank == check.rawValue } > 1 }
        let classes: [(String, Bool)] = [
            (Self.someIgnored, each.contains(where: \.isEmpty)),
            (Self.onlyIgnored, each.allSatisfy(\.isEmpty)),
            (Self.severalCompared, effects.count > 1),
            (Self.stateAndKey, ranks.contains { $0 < Check.heldKey.rawValue } && has([.heldKey, .addedKey])),
            (Self.rulePair, rules.count > 1),
            (Self.heldAndAdded, has([.heldKey]) && has([.addedKey])),
            (Self.fieldPair, keys.values.contains { $0.count > 1 }),
            (Self.recordAndFamily, has([.heldKey, .addedKey]) && has([.family])),
            (Self.familyAndType, has([.family]) && has([.typeMissing, .typeAdded])),
            (Self.typeAndFile, has([.typeMissing, .typeAdded]) && has([.file, .fileGone])),
            (Self.missingAndAdded, has([.typeMissing]) && has([.typeAdded])),
            (Self.typePair, perturbations.contains(.typeMoved) && perturbations.contains(.typeGone)),
            (Self.typeFilePair, missing.values.contains { $0.count > 1 }),
            (Self.addedTypePair, several(.typeAdded)),
            (Self.filePair, has([.file]) && has([.fileGone])),
            (Self.goneFilePair, several(.fileGone)),
            (Self.familyPair, several(.family)),
            (Self.addedPair, named.isSuperset(of: [IndexCarryBase.addedKey, IndexCarryBase.lateKey])),
            (Self.heldSide, perturbations.contains(where: \.isHeldSide)),
            (Self.unheldEdited, editsUnheld(in: base))
        ]
        return classes.filter(\.1).map(\.0)
    }
}
