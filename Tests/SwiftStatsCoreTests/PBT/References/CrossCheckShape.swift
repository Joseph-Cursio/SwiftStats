//
//  CrossCheckShape.swift
//  SwiftStatsCoreTests
//
//  What the cross-check's block holds around its items (M7b PBT round 2,
//  R2.14 `summariesFollowTheSets` and R2.16 `crossCheckJSONRoundTrips`),
//  written from the words of the M7b design (`Docs/m7b-design-v2.md`)
//  apart from the product's cross-check, which its author did not read,
//  but for the spelling of one list (below):
//  - `agreements`, the equal pairs, values, edges, referrers and cycles
//    (§6.2's last sentence), and `excluded`, the pairs left out (§6.2.1);
//  - both sides of every module value (§6.2.2), with the one-sided pairs
//    that feed it and whether they explain the difference (§6.3.1);
//  - the layout of `counts` and `countsBySide` over the block's items
//    (§6.6), and the two fixed lists (§6.6, §6.4);
//  - in `+Sides`, what each side has per family; in `+Values`, the module
//    values; in `+Keys`, the JSON keys of the block, its items and their
//    endpoints (§6.6).
//
//  Everything is counted after §6.2's merge, per merged key and never per
//  stored row: "their facts are merged under it", then "the distinct (from
//  key, to key) pairs", referrers "by endpoint key", cycles "by endpoint
//  key". So two stored edges under one shared key agree once. A production
//  target is any that isn't a test target, a plugin included.
//
//  It shares with the product the design's words, and how
//  `noIndexCounterpart` spells some of them: §6.4 names those values in
//  words, and where §2 left a choice of name, or of one name for several
//  columns (`byReceiver`), the list was finished from the product's output
//  in `Tests/Fixtures/AllKinds.golden.json`. So a wrong spelling or a wrong
//  split there could be shared; which values the list has is checked
//  against §2's tables (`CrossCheckShapeTests+Keys`). It reads the
//  reference's facts (`CrossCheckReference.Facts`), through the adapter the
//  other cross-check references use, and that reference's §5.2 mask bits;
//  a block's items come as `CrossCheckListing`s. Kinds, families, sides and
//  value names are the design's spellings, as texts.
//

/// The cross-check block's summaries, module values and fixed lists.
enum CrossCheckShape {
    /// An import pair.
    struct Pair: Hashable, Sendable {
        /// The importing target.
        let source: String
        /// The imported module.
        let target: String
    }

    /// Two types by key: an edge's source then its target, or a referrer's
    /// owner then the type it refers to.
    struct KeyPair: Hashable, Sendable {
        /// The edge's source, or the owner.
        let source: CrossCheckReference.Key
        /// The edge's target, or the type referred to.
        let target: CrossCheckReference.Key
    }

    /// An entry of `agreements`.
    struct Agreement: Hashable, Sendable {
        /// The family.
        let family: String
        /// How many of its members both sides have.
        let count: Int
    }

    /// The block's `excluded`.
    struct Excluded: Hashable, Sendable {
        /// Pairs from a target to itself.
        let selfPairs: Int
        /// Pairs to a module of `implicitModules`.
        let implicitModulePairs: Int
    }

    /// An entry of `counts`.
    struct KindCount: Hashable, Sendable {
        /// The kind.
        let kind: String
        /// The items of it.
        let count: Int
    }

    /// An entry of `countsBySide`.
    struct SideCount: Hashable, Sendable {
        /// The kind.
        let kind: String
        /// The family.
        let family: String
        /// The side; nil for module values.
        let side: String?
        /// The items of all three.
        let count: Int
    }

    /// Design §6.3's 28 kinds in the table's order, then `unclassified`.
    static let kindList = [
        "buildConfiguration", "pluginTarget", "noIndexValue", "noSyntaxValue", "identityShared",
        "crossModuleCycle", "crossModule", "systemModule", "reexport", "testScope",
        "extensionPlacement", "nestingFamily", "localTypePlacement", "qualifierReference", "signatureExpression",
        "attributeName", "ownerlessReferrer", "nestedFunctionCall", "localTypeConstructor", "labels",
        "inferredReceiver", "implicitMemberCase", "overloadMerge", "receiverSplit", "typealiasExpansion",
        "callableValue", "implicitOnly", "unindexedSymbol",
        "unclassified"
    ]

    /// Design §6.6's `notProducedInM7b`, the rows §6.3 marks "fan-out only".
    static let notProducedInM7b = [
        "nestedFunctionCall", "localTypeConstructor", "labels", "overloadMerge", "receiverSplit", "callableValue",
        "unindexedSymbol"
    ]

    /// Design §6.4's `noIndexCounterpart`. §6.4 names the values in words,
    /// in this order; each is spelled here as the column §2 stores it in,
    /// and `byReceiver`, eight columns there, as its JSON object. Finished
    /// from the product's output (this file's header).
    static let noIndexCounterpart = [
        // "fan-out and its side counts, byReceiver, distinct base names, macro expansions" (§2.1)
        "fanOut", "fanOutImplicitMember", "fanOutChained", "byReceiver", "distinctBaseNames", "macroExpansions",
        // "the parameter extras" (§2.1, §2.2's five)
        "defaultedParameters", "variadicParameters", "inoutParameters", "closureParameters",
        "escapingClosureParameters",
        // "global, static and singleton references" (§2.1)
        "globalRefs", "mutableGlobalRefs", "staticRefs", "mutableStaticRefs", "singletonRefs",
        // "the sizes" (§2.3, every row taken from SwiftCodeMetrics' sizes)
        "nom", "instanceMembers", "staticMembers", "initialisers", "computedProperties", "subscripts", "noa",
        "caseCount",
        // "WMC, LCOM4 and its null reasons" (§2.3)
        "wmcCognitive", "wmcDecisions", "wmcIsDefaults", "lcom4", "lcom4NullReason",
        // "the ce split (concrete, protocol, view, namespace), ceFamily, internalRefs" (§2.3)
        "ceConcrete", "ceProtocol", "ceView", "ceNamespace", "ceFamily", "internalRefs",
        // "external and platform name counts, unresolved and ambiguous names, hasKnownAttachedMacro" (§2.3)
        "externalNameCount", "platformNameCount", "unresolvedTypeRefs", "ambiguousTypeRefs", "hasKnownAttachedMacro",
        // "ceWithReexports and caWithReexports; import conditions" (§2.5)
        "ceWithReexports", "caWithReexports", "conditions"
    ]

    /// Design §6.6's families, in their one order.
    static let familyList = ["modulePairs", "moduleValues", "edges", "referrers", "cycles", "testModules"]
    /// Design §6.7's sides, in order; nil is a module value's.
    static let sideList: [String?] = ["index", "syntax", nil]
    /// The modules §6.2.1 leaves the pairs to out of.
    static let implicitModules: Set<String> = ["Swift", "_Concurrency", "_StringProcessing"]

    /// `agreements`: for each family §6.2's last sentence names, in §6.6's
    /// order, what both sides have. The sentence names no agreement of
    /// `testModules`, a family only the syntax side has, so it has no entry.
    static func agreements(_ facts: CrossCheckReference.Facts) -> [Agreement] {
        let counts = [
            syntaxPairs(facts).intersection(indexPairs(facts)).count,
            moduleValues(facts).filter(\.agrees).count,
            syntaxEdges(facts).intersection(indexEdges(facts)).count,
            syntaxReferrers(facts).intersection(indexOwners(facts)).count,
            syntaxCycles(facts).intersection(indexCycles(facts)).count
        ]
        return zip(familyList, counts).map { Agreement(family: $0, count: $1) }
    }

    /// `excluded` (§6.2.1): the syntax pairs left out, as distinct (from,
    /// to), not their import facts. A pair that is both is a self pair,
    /// the one §6.2.1 names first.
    static func excluded(_ facts: CrossCheckReference.Facts) -> Excluded {
        let stored = storedPairs(facts)
        let selves = stored.filter { $0.source == $0.target }
        let implicit = stored.subtracting(selves).filter { implicitModules.contains($0.target) }
        return Excluded(selfPairs: selves.count, implicitModulePairs: implicit.count)
    }

    /// `counts` over a compared block's `items` (§6.6): every kind M7b can
    /// produce, in list order, zeros included, `unclassified` last.
    static func counts(of items: [CrossCheckListing]) -> [KindCount] {
        kindList
            .filter { notProducedInM7b.contains($0) == false }
            .map { kind in KindCount(kind: kind, count: items.count { $0.kind == kind }) }
    }

    /// `countsBySide` over `items` (§6.6, §6.7): the non-zero counts of each
    /// kind, family and side, in that order.
    static func countsBySide(of items: [CrossCheckListing]) -> [SideCount] {
        let slots = Dictionary(grouping: items) { [$0.kind, $0.family, $0.side] }
        return kindList.flatMap { kind in
            familyList.flatMap { family in
                sideList.compactMap { side in
                    let count = slots[[kind, family, side], default: []].count
                    return count == 0 ? nil : SideCount(kind: kind, family: family, side: side, count: count)
                }
            }
        }
    }
}
