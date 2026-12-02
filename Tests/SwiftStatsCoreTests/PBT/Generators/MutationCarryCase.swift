//
//  MutationCarryCase.swift
//  SwiftStatsCoreTests
//
//  One input of the mutation carry model (design §5.1): the tree both
//  scans saw and three to six distinct perturbations of the mutation
//  catalogue, in the order they are applied, read from a `CarryDraw`. The
//  classes its tally counts say which laws a case can test: the ignored
//  perturbations among its own (carried, then carried again: monotonicity
//  and the fixed point), several compared ones (order), a state check
//  failing with a key check, a held key failing with an added one, a
//  record check failing with a file check, a file holding mapped mutants
//  failing with a file now scanned, both files whose NFC order differs
//  from their byte order failing, both files now scanned holding unparsed
//  mutants failing, both added keys failing, a held-side command, and a held-side
//  command removing what an S-side perturbation touches.
//

import Testing

/// A tree and a set of mutation carry perturbations.
struct MutationCarryCase: Sendable, CustomTestStringConvertible {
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
    /// The class of a case failing a record's check and a file's.
    static let recordAndFile = "a record check and a file check failing"
    /// The class of a case failing a mapped file's check and an unparsed
    /// file's.
    static let fileAndUnparsed = "a mapped file and an unparsed file failing"
    /// The class of a case failing the checks of both files whose NFC
    /// order differs from their byte order.
    static let nfcPair = "Café.swift and Caff.swift failing"
    /// The class of a case adding both production records, keyed first
    /// and last.
    static let addedPair = "both added keys failing"
    /// The class of a case failing the checks of both files now scanned
    /// that hold unparsed mutants.
    static let unparsedPair = "Excluded.swift and Latin1.swift failing"
    /// The class of a case holding a held-side command.
    static let heldSide = "a held-side command"
    /// The class of a case removing H's mutants that name or lie in what
    /// an S-side perturbation touches.
    static let unheldEdited = "H holding no mutant in what S edits"
    /// The classes the property requires to fire.
    static let required = [someIgnored, severalCompared, stateAndKey, heldAndAdded, recordAndFile, heldSide]

    /// The tree both scans saw.
    let tree: MutationCarryBase.Tree
    /// The perturbations, distinct, in the order they are applied.
    let perturbations: [CarryGen.MutationPerturbation]

    /// The tree and the perturbations, by name.
    var testDescription: String {
        "\(tree) tree, \(perturbations.map(\.testDescription).joined(separator: ", "))"
    }

    /// Whether a held-side command and a perturbation of S touch one
    /// record or one file.
    var editsUnheld: Bool {
        let commands = perturbations.filter(\.isHeldSide)
        return perturbations.contains { edit in
            edit.isHeldSide == false && commands.contains { command in
                (command.target != nil && command.target == edit.target)
                    || (command.file != nil && command.file == edit.file)
            }
        }
    }

    /// The case `draw` reads: its base among the trees, its picks among the
    /// catalogue.
    init(draw: CarryDraw) {
        let trees = MutationCarryBase.Tree.allCases
        let catalogue = CarryGen.MutationPerturbation.allCases
        self.init(
            tree: trees[draw.base(among: trees.count)],
            perturbations: draw.indices(among: catalogue.count).map { catalogue[$0] }
        )
    }

    /// The case of `tree` and `perturbations`.
    init(tree: MutationCarryBase.Tree, perturbations: [CarryGen.MutationPerturbation]) {
        self.tree = tree
        self.perturbations = perturbations
    }

    /// The perturbations' effects on `base`, each applied with the others.
    func effects(in base: MutationCarryBase) -> [CarryEffect] {
        perturbations.flatMap { $0.effects(in: base, among: perturbations) }
    }

    /// The perturbations `base`'s carry ignores, each applied with the
    /// others, in order.
    func ignored(in base: MutationCarryBase) -> [CarryGen.MutationPerturbation] {
        perturbations.filter { $0.effects(in: base, among: perturbations).isEmpty }
    }

    /// The classes the case falls in on `base`.
    func labels(in base: MutationCarryBase) -> [String] {
        typealias Check = CarryGen.MutationCheck
        let each = perturbations.map { $0.effects(in: base, among: perturbations) }
        let effects = each.flatMap(\.self)
        let ranks = Set(effects.map(\.rank))
        let ignored = each.filter(\.isEmpty)
        let state = ranks.contains { $0 < Check.heldKey.rawValue }
        let keys = ranks.contains { $0 >= Check.heldKey.rawValue }
        let records = ranks.contains(Check.heldKey.rawValue) || ranks.contains(Check.addedKey.rawValue)
        let files = ranks.contains(Check.file.rawValue) || ranks.contains(Check.unparsed.rawValue)
        let named = Set(effects.compactMap(\.key))
        let nfc = named.isSuperset(of: [MutationCarryBase.precomposed, MutationCarryBase.caff])
        let unparsed = named.isSuperset(of: [CarryGen.excludedFile, MutationCarryBase.latin1])
        let added = named.isSuperset(of: [CarryGen.mutationAddedKey, CarryGen.mutationLateKey])
        let classes: [(String, Bool)] = [
            (Self.someIgnored, ignored.isEmpty == false),
            (Self.onlyIgnored, ignored.count == perturbations.count),
            (Self.severalCompared, effects.count > 1),
            (Self.stateAndKey, state && keys),
            (Self.heldAndAdded, ranks.isSuperset(of: [Check.heldKey.rawValue, Check.addedKey.rawValue])),
            (Self.recordAndFile, records && files),
            (Self.fileAndUnparsed, ranks.isSuperset(of: [Check.file.rawValue, Check.unparsed.rawValue])),
            (Self.nfcPair, nfc),
            (Self.unparsedPair, unparsed),
            (Self.addedPair, added),
            (Self.heldSide, perturbations.contains(where: \.isHeldSide)),
            (Self.unheldEdited, editsUnheld)
        ]
        return classes.filter(\.1).map(\.0)
    }
}
