//
//  CrossCheckCauses+Evidence.swift
//  SwiftStatsCoreTests
//
//  Family group (b), first part: edges between two types that both sides
//  hold, of one target and two nesting families, told apart by how the
//  references behind them are written. An edge on one side gives the
//  referrer it implies as well (§6.3.1), which `CrossCheckWorld` derives.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// How a syntax edge's references are written.
    private struct Written: Sendable {
        /// Their edge kinds.
        let kinds: [String]
        /// Whether each spells the type through an alias.
        let isAlias: Bool
        /// How many are under an `#if`; nil when they weren't counted.
        let conditional: Int?
    }

    /// The entries told apart by evidence.
    static let evidence = [
        qualifierMention, defaultArgument, extensionHead, attributeMention, inferredMember, enumCase,
        implicitReference, plainMention, plainMentionAndCase, plainMentionAndAttribute, plainMentionAndMember,
        plainMentionAndImplicit, qualifierAndDefaultArgument, attributeBesideOtherSites, aliasedReferences,
        aliasDeclaration, conditionalReferences, conditionalAliasedReferences, partlyConditionalReferences,
        uncountedConditionalReferences, straySyntaxEdge, unreferencedEdge
    ]

    /// `A.B` names `B`, and `A` only on the way. "Named only as a qualifier
    /// (`A` in `A.B`)."
    static let qualifierMention = indexOnly(
        "qualifierMention", .qualifierReference, .indexEvidence, [.typeMention, .siteQualifier]
    )

    /// A parameter's default value or an attribute's argument names the
    /// type. "Named in a default argument, an attribute argument or an
    /// extension's generic arguments, which SwiftCodeMetrics doesn't walk."
    static let defaultArgument = indexOnly(
        "defaultArgument", .signatureExpression, .indexEvidence, [.typeMention, .siteSignature]
    )

    /// An extension's extended type's generic argument or its `where` clause
    /// names the type: `defaultArgument`'s sentence, its last case.
    static let extensionHead = indexOnly(
        "extensionHead", .signatureExpression, .indexEvidence, [.typeMention, .siteExtensionHead]
    )

    /// `@LineBuilder` on a parameter. "Named as an attribute (a result
    /// builder, a global actor, a property wrapper on a local variable or
    /// parameter), for which SwiftCodeMetrics makes no type edge."
    static let attributeMention = indexOnly(
        "attributeMention", .attributeName, .indexEvidence, [.typeMention, .siteAttributeName]
    )

    /// `make().run()`. "A member of a value whose type is never named: the
    /// index resolves it, syntax can't."
    static let inferredMember = indexOnly("inferredMember", .inferredReceiver, .indexEvidence, .member)

    /// `.idle` where a value of the enum is expected. "An enum case reached
    /// as `.case` or in a pattern, the type never named."
    static let enumCase = indexOnly("enumCase", .implicitMemberCase, .indexEvidence, .memberCase)

    /// A literal builds the type. "Only implicit references (literal
    /// initialisers, `for … in` iterators)."
    static let implicitReference = indexOnly("implicitReference", .implicitOnly, .indexEvidence, .implicit)

    /// A plain written mention that the syntax side has no edge for: "no
    /// rule explains it".
    static let plainMention = indexOnly("plainMention", .unclassified, .alone, CrossCheckWorld.plain)

    /// A plain mention and a case of one enum. The type is named, so the
    /// meaning of `implicitMemberCase` ("the type never named") is false,
    /// and "no rule explains it".
    static let plainMentionAndCase = indexOnly(
        "plainMentionAndCase", .unclassified, .alone, [CrossCheckWorld.plain, .memberCase]
    )

    /// An attribute and a plain mention name one type. SwiftCodeMetrics
    /// makes no edge for the attribute's name, but the plain one should have
    /// given it: "no rule explains it".
    static let plainMentionAndAttribute = indexOnly(
        "plainMentionAndAttribute", .unclassified, .alone, [CrossCheckWorld.plain, .siteAttributeName]
    )

    /// A plain mention and a member reached through a value. The meaning of
    /// `inferredReceiver` ("a member of a value whose type is never named") is
    /// false, and "no rule explains it".
    static let plainMentionAndMember = indexOnly(
        "plainMentionAndMember", .unclassified, .alone, [CrossCheckWorld.plain, .member]
    )

    /// A plain mention and a literal that builds the type. The references
    /// aren't "only implicit references": "no rule explains it".
    static let plainMentionAndImplicit = indexOnly(
        "plainMentionAndImplicit", .unclassified, .alone, [CrossCheckWorld.plain, .implicit]
    )

    /// A qualifier and a default argument name one type. It isn't "named
    /// only as a qualifier"; it is "named in a default argument", though the
    /// qualifier's kind comes first in the list.
    static let qualifierAndDefaultArgument = indexOnly(
        "qualifierAndDefaultArgument", .signatureExpression, .alone, [.typeMention, .siteQualifier, .siteSignature]
    )

    /// An attribute names the type, and so do a default argument, a qualifier
    /// and an extension's head. "A pair that names the type as an attribute
    /// and also in a default value, as a qualifier or in an extension's head
    /// is `attributeName`" (erratum E10), though `signatureExpression` comes
    /// first in the list.
    static let attributeBesideOtherSites = indexOnly(
        "attributeBesideOtherSites",
        .attributeName,
        .alone,
        [.typeMention, .siteAttributeName, .siteSignature, .siteQualifier, .siteExtensionHead]
    )

    /// Every reference spells the type through an alias. "Spelled through a
    /// typealias: SwiftCodeMetrics expands it, the index stops at the
    /// alias."
    static let aliasedReferences = syntaxOnly(
        "aliasedReferences",
        .typealiasExpansion,
        .syntaxEvidence,
        Written(kinds: ["signature"], isAlias: true, conditional: 0)
    )

    /// `typealias Alias = B` in `A`. "An edge whose `kinds` contain
    /// `typealias` is decided by the kind instead" (§2.4), with
    /// `aliasedReferences`' meaning.
    static let aliasDeclaration = syntaxOnly(
        "aliasDeclaration",
        .typealiasExpansion,
        .syntaxEvidence,
        Written(kinds: ["typealias"], isAlias: false, conditional: 0)
    )

    /// Two types always compiled, every reference between them in an
    /// inactive `#if` branch. "Under an `#if`: SwiftCodeMetrics reads every
    /// branch, the index only the active one" (with erratum E15).
    static let conditionalReferences = syntaxOnly(
        "conditionalReferences",
        .buildConfiguration,
        .alone,
        Written(kinds: ["signature"], isAlias: false, conditional: CrossCheckWorld.referenceCount)
    )

    /// `aliasedReferences` with every reference in an `#if` as well. That
    /// they are is "the last rule tried, although its kind is first in the
    /// list, so no edge that had a kind gets another" (erratum E15).
    static let conditionalAliasedReferences = syntaxOnly(
        "conditionalAliasedReferences",
        .typealiasExpansion,
        .alone,
        Written(kinds: ["signature"], isAlias: true, conditional: CrossCheckWorld.referenceCount)
    )

    /// `conditionalReferences` with one reference outside the `#if`, which
    /// the index reads: "no rule explains it".
    static let partlyConditionalReferences = syntaxOnly(
        "partlyConditionalReferences",
        .unclassified,
        .alone,
        Written(kinds: ["signature"], isAlias: false, conditional: 1)
    )

    /// A syntax-only edge for which no one counted the references under an
    /// `#if`. Erratum E15 asks for every reference to be in one, which
    /// nothing says here: "no rule explains it".
    static let uncountedConditionalReferences = syntaxOnly(
        "uncountedConditionalReferences",
        .unclassified,
        .alone,
        Written(kinds: ["signature"], isAlias: false, conditional: nil)
    )

    /// A plain syntax edge that the index doesn't have: "no rule explains
    /// it".
    static let straySyntaxEdge = syntaxOnly(
        "straySyntaxEdge",
        .unclassified,
        .alone,
        Written(kinds: ["signature", "stored_property"], isAlias: false, conditional: 0)
    )

    /// A syntax-only edge with no reference counted, in an `#if` or out of
    /// one. Erratum E15 gives `buildConfiguration` only to an edge that "has
    /// references and every one is in an `#if`": "no rule explains it".
    static let unreferencedEdge = CrossCheckCause(
        name: "unreferencedEdge",
        group: .edges,
        place: .slot,
        kind: .unclassified,
        role: .alone
    ) { world, site in
        world.changeSyntaxEdge(site.from, site.into) { edge in
            CrossCheckFacts.SyntaxEdge(
                source: edge.source,
                target: edge.target,
                kinds: edge.kinds,
                targetClass: edge.targetClass,
                aliasOnly: false,
                references: 0,
                conditionalReferences: 0,
                file: edge.file,
                line: edge.line
            )
        }
        world.state(.unclassified, .edges, .syntax, site.key)
    }

    /// An entry whose item is M7's edge at its site, of the bits `mask`.
    private static func indexOnly(
        _ name: String,
        _ kind: CrossCheckKind,
        _ role: CrossCheckCause.Role,
        _ mask: TypeEdgeMask
    ) -> CrossCheckCause {
        CrossCheckCause(name: name, group: .edges, place: .slot, kind: kind, role: role) { world, site in
            world.refer(site.from, site.into, from: CrossCheckWorld.module(of: site.from), by: mask)
            world.state(kind, .edges, .index, site.key)
        }
    }

    /// An entry whose item is the syntax edge at its site.
    private static func syntaxOnly(
        _ name: String,
        _ kind: CrossCheckKind,
        _ role: CrossCheckCause.Role,
        _ written: Written
    ) -> CrossCheckCause {
        CrossCheckCause(name: name, group: .edges, place: .slot, kind: kind, role: role) { world, site in
            world.changeSyntaxEdge(site.from, site.into) { edge in
                CrossCheckWorld.edge(
                    edge.source,
                    edge.target,
                    kinds: written.kinds,
                    isAlias: written.isAlias,
                    conditional: written.conditional
                )
            }
            world.state(kind, .edges, .syntax, site.key)
        }
    }
}
