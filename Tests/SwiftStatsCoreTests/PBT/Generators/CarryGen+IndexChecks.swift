//
//  CarryGen+IndexChecks.swift
//  SwiftStatsCoreTests
//
//  The index carry's order of checks (design §5.1, M2), as its catalogue
//  (`CarryGen+Index.swift`) names them: the checks, each a rank of
//  `CarryEffect` (the state, each reader's rules in `IndexCarry`'s order,
//  the held keys, the added key, the families, the types gone or moved,
//  the types added, the scanned files, the files no longer scanned); the
//  fields of a held key, each a field of `CarryEffect`, in the order the
//  carry checks them; the rules the catalogue changes in H, one per rule
//  the header lists; the words of its reasons; and the effects of the
//  type perturbations, which name the type.
//

@testable import SwiftStatsCore

extension CarryGen {
    /// The index carry's checks, in its order; the raw value is the rank
    /// (`CarryEffect.rank`). The rules are checked in `IndexCarry`'s
    /// order of collectors and options.
    enum IndexCheck: Int, CaseIterable {
        /// Both scans saw a commit.
        case commit
        /// Both saw the same tree.
        case tree
        /// H's build `map:` rule is this build's.
        case buildMap
        /// H's build `warnings:` rule.
        case buildWarnings
        /// H's index `units:` rule.
        case indexUnits
        /// H's index `usr:` rule.
        case indexUSR
        /// H's index `references:` rule.
        case indexReferences
        /// H's index `types:` rule.
        case indexTypes
        /// H's index `edges:` rule (M7b).
        case indexEdges
        /// H's periphery `classes:` rule.
        case peripheryClasses
        /// H's periphery `map:` rule.
        case peripheryMap
        /// Each held key, in sorted order, field by field.
        case heldKey
        /// The least key H doesn't hold.
        case addedKey
        /// The least family id H's references name that S lacks.
        case family
        /// Each held type gone or over another span, in order.
        case typeMissing
        /// The least type H didn't have.
        case typeAdded
        /// Each scanned file, by path: new, or other bytes.
        case file
        /// The least path H hashed that isn't scanned.
        case fileGone
    }

    /// The fields the index carry checks for a held key, in its order;
    /// the raw value is the field (`CarryEffect.field`).
    enum IndexField: Int {
        /// The key names a record.
        case gone
        /// Its file.
        case file
        /// Its full span.
        case span
        /// Its family.
        case family
        /// Its owning type and that type's file.
        case type
    }

    /// A rule of the index carry's that a perturbation of H's run options
    /// changes.
    struct IndexRule: Sendable {
        /// The check that compares it.
        let check: IndexCheck
        /// The collector whose option names it.
        let collector: String
        /// What the option starts with, before a space, as the refusal
        /// names it (`map:`).
        let lead: String
        /// Whether the perturbation drops the option rather than give
        /// another rule, as a run from before the rule existed has none.
        var isMissing = false
    }

    /// The rule each rule perturbation changes: every rule `IndexCarry`'s
    /// header lists ("`build`'s `map:` and `warnings:`, `index`'s `units:`,
    /// `usr:`, `references:`, `types:` and, from M7b, `edges:`,
    /// `periphery`'s `classes:` and `map:`"), each checked in that order;
    /// `edges:` is dropped, as an M7 run lacks it.
    static let indexRules: [IndexPerturbation: IndexRule] = [
        .buildMapRule: IndexRule(check: .buildMap, collector: BuildAdapter.name, lead: "map:"),
        .buildWarningsRule: IndexRule(check: .buildWarnings, collector: BuildAdapter.name, lead: "warnings:"),
        .indexUnitsRule: IndexRule(check: .indexUnits, collector: IndexAdapter.name, lead: "units:"),
        .indexUSRRule: IndexRule(check: .indexUSR, collector: IndexAdapter.name, lead: "usr:"),
        .indexReferencesRule: IndexRule(check: .indexReferences, collector: IndexAdapter.name, lead: "references:"),
        .indexTypesRule: IndexRule(check: .indexTypes, collector: IndexAdapter.name, lead: "types:"),
        .indexEdgesRule: IndexRule(check: .indexEdges, collector: IndexAdapter.name, lead: "edges:", isMissing: true),
        .peripheryClassesRule: IndexRule(check: .peripheryClasses, collector: PeripheryAdapter.name, lead: "classes:"),
        .peripheryMapRule: IndexRule(check: .peripheryMap, collector: PeripheryAdapter.name, lead: "map:")
    ]

    /// What the index carry's refusal says of each held key's field.
    static let fieldWords: [IndexField: String] = [
        .gone: gone,
        .file: "is in another file now",
        .span: otherSpan,
        .family: "belongs to another family now",
        .type: "belongs to another type now"
    ]
    /// What it says of a key or span over other lines or columns.
    static let otherSpan = "spans other lines or columns now"
    /// What it says of a key, or a type, it holds no results for.
    static let unindexed = "has no index results"
    /// What it says of a family or type gone.
    static let goneNow = "is gone now"
    /// What it says of a file scanned that the index didn't hash.
    static let newlyScanned = "is scanned now, but wasn't when the index was built"

    /// The type each type perturbation edits, by name: gone from its file
    /// or over another span in H's, or added in S's (`Hidden` gone from
    /// `Shapes.swift` and added in `Other.swift` by `typeRefiled`).
    static let typeNames: [IndexPerturbation: String] = [
        .typeGone: "Alpha", .typeGoneLater: "Beta", .typeMoved: "Box", .typeRefiled: "Hidden",
        .typeAdded: IndexCarryBase.extraType, .typeAddedEarlier: IndexCarryBase.zebraType
    ]

    /// What the index carry's refusal says of a rule `lead` of collector
    /// `name` that isn't this build's: under another rule, or, when the
    /// run has no option of that lead at all (`missing`), without one,
    /// before M7b (M7b design §5.5).
    static func otherRule(_ name: String, _ lead: String, missing: Bool) -> String {
        missing
            ? "`\(name)` was collected without an `\(lead)` rule (before M7b)"
            : "`\(name)` was collected under another `\(lead)` rule"
    }

    /// The effects of a type perturbation, as `typesRefusal`'s docstring
    /// and words give them: a held type gone ("type `Alpha` in
    /// `Sources/Lib/Shapes.swift` is gone now") or over another span, or a
    /// type added ("has no index results"), keyed by its file, its words
    /// naming the type, its field the name's place among `typeNames`' in
    /// `String` order, so of two types of one file failing one check the
    /// earliest effect is the least by name (types in order: by file, then
    /// name).
    static func typeEffects(of perturbation: IndexPerturbation) -> [CarryEffect] {
        let name = typeNames[perturbation] ?? ""
        let field = Set(typeNames.values).sorted().firstIndex(of: name) ?? 0
        let effect = { (check: IndexCheck, file: String, words: String) in
            CarryEffect(rank: check.rawValue, key: file, words: "`\(name)` in `\(file)` \(words)", field: field)
        }
        let file = perturbation.file ?? ""
        switch perturbation {
        case .typeAdded, .typeAddedEarlier:
            return [effect(.typeAdded, file, unindexed)]

        case .typeMoved:
            return [effect(.typeMissing, file, otherSpan)]

        case .typeRefiled:
            return [effect(.typeMissing, file, goneNow), effect(.typeAdded, IndexCarryBase.otherFile, unindexed)]

        default:
            return [effect(.typeMissing, file, goneNow)]
        }
    }

    /// The effect of a held key's `field` failing for `key`.
    static func effect(_ field: IndexField, key: String) -> CarryEffect {
        CarryEffect(rank: IndexCheck.heldKey.rawValue, key: key, words: fieldWords[field] ?? "", field: field.rawValue)
    }
}
