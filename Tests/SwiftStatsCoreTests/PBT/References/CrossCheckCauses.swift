//
//  CrossCheckCauses.swift
//  SwiftStatsCoreTests
//
//  The catalogue of planted causes for the cross-check (M7b PBT round
//  2). Each entry is one edit of an abstract package's facts, with the
//  kind its item takes by the meaning `Docs/m7b-design-v2.md` §6.3 prints
//  for that kind. Its author read the design without the deciding rules
//  (§1.2, §2.3–§2.5, §3, §5, §6 less the rule column) and not the
//  classifier, its reference model or its tests.
//
//  Some entries were corrected or added after the first run against the
//  cross-check, by someone who had read it. Those of the first two kinds quote
//  the sentence that settles them, one the first author hadn't been given:
//  - from the deciding rules themselves, `conditionalSystemImport` (row 1),
//    `siblingsNamedAbroad` (row 11), `localNamedByItsOwner`,
//    `localInNestedFunctionNamedByItsOwner` and
//    `localInInitialValueNamedByItsOwner` (row 12), `localNamedAbroad` (row
//    13) and `aliasOfExtensionGroup` (row 25). These seven hold the code to
//    its own rule, not to the printed meaning;
//  - from an erratum or `Docs/m7b-decisions.md`, `toolchainImport`,
//    `attributeBesideOtherSites`, `conditionalAliasedReferences`,
//    `localOfUnmeasuredOwner`, `localInMethodOfUnmeasuredOwner`,
//    `localOnTwoTypesRecord`, `privateFamilyMember`, `aliasOfEnclosingType`
//    and `unreferencedEdge`;
//  - from a printed meaning, for a shape first left out,
//    `localMissedByIndex`, `typeInConditionalType`,
//    `typeInConditionalExtension`, `namelessConditionalType`,
//    `localInMethodOfPrivateType`, `strayCycleBesideUnmeasured`,
//    `plainMentionAndMember`, `plainMentionAndImplicit`,
//    `containerNamesUnmeasuredType`, `nestedTypeOfNamingType`,
//    `cycleBesidePlainMention` and `localInLocalType`;
//  - from §3.5's paragraph of 2026-12-27, on which local types of one name
//    share a key, `localsOfOneName`, `localBesideNamesakes`,
//    `localBesideUnnamedNamesake` and all of `+LocalNames` and
//    `+LocalCycles`.
//
//  Each entry quotes the sentence it rests on. The entries are in
//  `+Modules`, `+Evidence`, `+Ends`, `+Placement`, `+Enclosing`, `+Cycles`,
//  `+Locals`, `+LocalTwins`, `+NamedLocals`, `+LocalNames` and
//  `+LocalCycles`.
//
//  How a meaning is read:
//  - A meaning explains an item when it accounts for every reference behind
//    it. A plain written mention on M7's side is one SwiftCodeMetrics reads
//    too, so where a mention at a site it doesn't read is joined by a plain
//    one, nothing explains the missing syntax edge. `localNamedAbroad` is
//    the exception: its kind says nothing of the mention abroad, and holds
//    since the owner decided that the rule reads "no mask bit"
//    (`Docs/m7b-decisions.md`, E5).
//  - "Never named" and "named only as" hold for all the item's references.
//  - An item no meaning explains is `unclassified`: "no rule explains it".
//
//  Shapes known to have no entry, since no meaning and no sentence outside
//  the rule column says what they are; the reference model judges them:
//  - two types of different names that are local to methods of one nameless
//    type (`namelessConditionalType`), and whether they are one family;
//  - a type under an `#if` that the index holds all the same.
//
//  Two shapes are left out because a sentence and a rule disagree, and the
//  item is `unclassified`:
//  - a type named at home where SwiftCodeMetrics doesn't read it (in a
//    default argument, say), or not named at all, and plainly in an extension
//    in another target. Each reference has a meaning, but the mask doesn't
//    say which was where (`CrossCheckMixedPlacementTests`);
//  - a type in the initial value of a local type's stored property. Row 13
//    says its owner is "the type M7 credits", and its steps give another
//    (`namedInitialValueOwner` in `CrossCheckTests+NamedOwners`).
//
//  Of the shapes a meaning does settle, these have no entry, so the reference
//  model alone judges them:
//  - two types where the one an edge leaves, and not the one it leads to, is
//    in the other's family by the method it is local to or by its owner (row
//    12);
//  - an alias of a private type in one file, beside a type of another file
//    whose path that type's name begins (row 25);
//  - a plugin's import that a re-export would explain too (rows 2 and 9);
//  - a type's record with an empty path;
//  - a local type in a method of another local type, which is then its owner,
//    by its function too (row 13, `CrossCheckTests+NamedOwners`).
//  Others may be missing: a rule's clause that no entry reaches is judged by
//  the reference model alone.
//

@testable import SwiftStatsCore

/// The planted causes.
enum CrossCheckCauses {
    /// Every entry, by family group.
    static let all = modules + edges + cycles + locals

    /// The entries of `group`.
    static func entries(of group: CrossCheckCause.Group) -> [CrossCheckCause] {
        all.filter { $0.group == group }
    }
}
