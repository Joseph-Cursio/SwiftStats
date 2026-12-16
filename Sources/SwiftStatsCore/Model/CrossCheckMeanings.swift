//
//  CrossCheckMeanings.swift
//  SwiftStatsCore
//
//  The line printed for each kind of cross-check difference (M7b, design
//  §6.3's "Meaning (printed)" column): what the Markdown's counts table and
//  PRD §7.6 say a kind means. The fan-out kinds M7b can't produce read
//  "fan-out only".
//

/// The printed meaning of each cross-check kind.
enum CrossCheckMeanings {
    /// Each kind's printed meaning, by kind.
    static let text: [CrossCheckKind: String] = [
        .buildConfiguration: "under an `#if`: SwiftCodeMetrics reads every branch, the index only the active one",
        .pluginTarget: "in a plugin target, whose units the index doesn't read",
        .noIndexValue: "the type has no index row for another reason",
        .noSyntaxValue: "the type has no SwiftCodeMetrics value",
        .identityShared: "several syntax types or USRs share M7's identity",
        .crossModuleCycle: "an index cycle across modules, closed by an extension of another module's type",
        .crossModule: "across modules; SwiftCodeMetrics' `ce` is module-local",
        .systemModule: "an import of a system module, which the index keeps no edge for",
        .reexport: "reached through `@_exported import`, with no importing file",
        .testScope: "a test target's type edges, outside the index's production scope",
        .extensionPlacement:
            "an extension's members: SwiftCodeMetrics credits the extension group, the index the extended type",
        .nestingFamily:
            "one nesting family: SwiftCodeMetrics leaves the whole family out, M7 only ancestor and descendant",
        .localTypePlacement:
            "a local type's stored properties: SwiftCodeMetrics credits the local type, M7 its enclosing type",
        .qualifierReference: "named only as a qualifier (`A` in `A.B`)",
        .signatureExpression: "named in a default argument, an attribute argument or an extension's generic "
            + "arguments, which SwiftCodeMetrics doesn't walk",
        .attributeName: "named as an attribute (a result builder, a global actor, a property wrapper on a local "
            + "variable or parameter), for which SwiftCodeMetrics makes no type edge",
        .ownerlessReferrer: "a free function, global or file that M7 counts as a referrer",
        .inferredReceiver: "a member of a value whose type is never named: the index resolves it, syntax can't",
        .implicitMemberCase: "an enum case reached as `.case` or in a pattern, the type never named",
        .typealiasExpansion: "spelled through a typealias: SwiftCodeMetrics expands it, the index stops at the alias",
        .implicitOnly: "only implicit references (literal initialisers, `for … in` iterators)",
        .unclassified: "no rule explains it"
    ]
}
