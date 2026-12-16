//
//  CrossCheckKind.swift
//  SwiftStatsCore
//
//  What explains one difference between the syntax side and the index side
//  (M7b, design §6.3, D6): a fixed, ordered list. Rows 1–28 are
//  compare.md's 22 kinds (its item 13 split in two), `pluginTarget`,
//  `crossModuleCycle`, `noSyntaxValue` (decided 2026-12-09) and
//  `localTypePlacement` (row 13, decided 2026-12-10, design erratum E5)
//  and `attributeName` (row 16, decided 2026-12-16, issue 40); the last is
//  `unclassified`. An item takes the first kind in this order whose rule
//  applies (`CrossCheck`). The group is compare.md's: A not comparable,
//  B scope, C placement and counting rules, D resolution and visibility;
//  A–C are differences of definition, D where the two readings disagree
//  about the code. Seven kinds are about fan-out, which M7b doesn't compare
//  (D3); they keep their places so the order doesn't move when an index
//  fan-out comes, and the JSON names them in `notProducedInM7b` instead of
//  counting them. The raw value is the JSON's camel-case name.
//

/// One kind of difference between the syntax and index sides.
public enum CrossCheckKind: String, CaseIterable, Sendable {
    /// Named as an attribute, for which SwiftCodeMetrics makes no type edge
    /// except on a stored property (row 16).
    case attributeName
    /// Under an `#if`: SwiftCodeMetrics reads every branch, the index only
    /// the active one (row 1).
    case buildConfiguration
    /// Fan-out only (row 26).
    case callableValue
    /// Across modules; SwiftCodeMetrics' `ce` is module-local (row 7).
    case crossModule
    /// An index cycle across modules, closed by an extension of another
    /// module's type (row 6).
    case crossModuleCycle
    /// An extension's members: SwiftCodeMetrics credits the extension
    /// group, the index the extended type (row 11).
    case extensionPlacement
    /// Several syntax types or USRs share M7's identity (row 5).
    case identityShared
    /// An enum case reached as `.case` or in a pattern, the type never
    /// named (row 22).
    case implicitMemberCase
    /// Only implicit references (row 27).
    case implicitOnly
    /// A member of a value whose type is never named (row 21).
    case inferredReceiver
    /// Fan-out only (row 20).
    case labels
    /// Fan-out only (row 19).
    case localTypeConstructor
    /// A local type's stored properties: SwiftCodeMetrics credits the
    /// local type, M7 its enclosing type (row 13).
    case localTypePlacement
    /// Fan-out only (row 18).
    case nestedFunctionCall
    /// One nesting family (row 12).
    case nestingFamily
    /// The type has no index row for another reason (row 3).
    case noIndexValue
    /// The type has no SwiftCodeMetrics value (row 4).
    case noSyntaxValue
    /// Fan-out only (row 23).
    case overloadMerge
    /// A free function, global or file that M7 counts as a referrer
    /// (row 17).
    case ownerlessReferrer
    /// In a plugin target, whose units the index doesn't read (row 2).
    case pluginTarget
    /// Named only as a qualifier (row 14).
    case qualifierReference
    /// Fan-out only (row 24).
    case receiverSplit
    /// Reached through `@_exported import`, with no importing file (row 9).
    case reexport
    /// Named in a default argument, an attribute argument or an
    /// extension's generic arguments (row 15).
    case signatureExpression
    /// An import of a system module, which the index keeps no edge for
    /// (row 8).
    case systemModule
    /// A test target's type edges (row 10).
    case testScope
    /// Spelled through a typealias (row 25).
    case typealiasExpansion
    /// No rule explains it (last).
    case unclassified
    /// Fan-out only (row 28).
    case unindexedSymbol

    /// Every kind in the list's order, `unclassified` last.
    public static let listed: [Self] = [
        .buildConfiguration, .pluginTarget, .noIndexValue, .noSyntaxValue, .identityShared, .crossModuleCycle,
        .crossModule, .systemModule, .reexport, .testScope, .extensionPlacement, .nestingFamily, .localTypePlacement,
        .qualifierReference, .signatureExpression, .attributeName, .ownerlessReferrer, .nestedFunctionCall,
        .localTypeConstructor, .labels, .inferredReceiver, .implicitMemberCase, .overloadMerge, .receiverSplit,
        .typealiasExpansion, .callableValue, .implicitOnly, .unindexedSymbol, .unclassified
    ]
    /// The fan-out kinds M7b can't produce, in list order.
    public static let notProducedInM7b: [Self] = [
        .nestedFunctionCall, .localTypeConstructor, .labels, .overloadMerge, .receiverSplit, .callableValue,
        .unindexedSymbol
    ]
    /// Every kind M7b can produce, in list order, `unclassified` last.
    public static let produced = listed.filter { notProducedInM7b.contains($0) == false }
    /// Each kind's place in the list, from 0.
    private static let places = Dictionary(uniqueKeysWithValues: listed.enumerated().map { ($1, $0) })

    /// Its place in the list, from 0: the earlier kind wins.
    var rank: Int {
        Self.places[self] ?? Self.listed.count
    }

    /// compare.md's group: `A` not comparable, `B` scope, `C` placement
    /// and counting rules, `D` resolution and visibility; `—` for
    /// `unclassified`, as the design's kind table prints it.
    public var group: String {
        switch self {
        case .buildConfiguration, .pluginTarget, .noIndexValue, .noSyntaxValue, .identityShared:
            "A"
        case .crossModuleCycle, .crossModule, .systemModule, .reexport, .testScope:
            "B"
        case .extensionPlacement, .nestingFamily, .localTypePlacement, .qualifierReference, .signatureExpression:
            "C"
        case .attributeName, .ownerlessReferrer:
            "C"
        case .nestedFunctionCall, .localTypeConstructor, .labels:
            "C"
        case .inferredReceiver, .implicitMemberCase, .overloadMerge, .receiverSplit, .typealiasExpansion:
            "D"
        case .callableValue, .implicitOnly, .unindexedSymbol:
            "D"
        case .unclassified:
            "—"
        }
    }

    /// The line the Markdown and PRD §7.6 print for it.
    public var meaning: String {
        CrossCheckMeanings.text[self] ?? "fan-out only"
    }

    /// The earliest of `kinds` in the list; nil when there are none.
    static func first(of kinds: some Sequence<Self>) -> Self? {
        kinds.min { $0.rank < $1.rank }
    }
}
