//
//  CrossCheckWorldGenTests+Counts.swift
//  SwiftStatsCoreTests
//
//  What `CrossCheckWorldGen`'s census counts in 1,000 draws of each family
//  group. An entry's count is of the draws whose items show its kind, and
//  `hidden:` with its name of those where an earlier kind on the same item
//  hides it. Group (d)'s second causes on one item are entries of group
//  (b), so those have counts there too, which its property doesn't need.
//  Each count is on a line, `<label>: <count>`, in the labels' order.
//

extension CrossCheckWorldGenTests {
    /// The counts that every group has: the shapes and the worlds' parts.
    static let sharedCounts = """
        no cause: 235
        one cause: 472
        two causes apart: 133
        two causes on one item: 160
        world: a cycle on both sides: 670
        world: a function of another target as a referrer: 512
        world: a local type named by an accessor's USR: 165
        world: a local type whose function has no Swift USR: 334
        world: a method's local type: 665
        world: a nested type with edges: 493
        world: a private type in another's file: 525
        world: a target listed before one it imports: 651
        world: a type nested in an extension group: 681
        world: a type path in two targets: 650
        world: an excluded import: 740
        world: an extension on its type's line: 332
        world: an extension under an #if: 502
        world: an import of a target with no Swift source: 499
        world: three production targets: 740
        world: two local types of one name: 322
        world: two local types that share a key: 51
        world: two production targets: 260
        world: two targets that import no other: 249
        world: two types on one line: 318
        """
    /// In how many of 50,000 draws, from another seed than the census's, the
    /// label comes that a property over the group needs and that comes least
    /// often: `conditionalMemberCycle`, `conditionalType`, `localInInitialValue`
    /// and an instability that an import of the target moves.
    static let leastShown = """
        cycles: 2920
        edges: 916
        locals: 1957
        modules: 2383
        """
    /// The digests of the first draws' descriptions.
    static let digests: [CrossCheckCause.Group: String] = [
        .cycles: "aff84dfdd05e906",
        .edges: "52db3a47f36d7ed0",
        .locals: "569f33fa3388f932",
        .modules: "ae8d6a61882b5eeb"
    ]
    /// The counts that hang on the causes, by group.
    static let groupCounts: [CrossCheckCause.Group: String] = [
        .cycles: cycleCounts, .edges: edgeCounts, .locals: localCounts, .modules: moduleCounts
    ]

    /// Group (c).
    private static let cycleCounts = """
        aliasCycle: 59
        attributeCycle: 60
        conditionalMemberCycle: 57
        crossModuleCycle: 57
        hidden: aliasCycle: 27
        hidden: attributeCycle: 13
        hidden: crossModuleCycle: 22
        hidden: memberCycle: 31
        hidden: qualifierCycle: 29
        hidden: sharedIndexKeyCycle: 14
        hidden: sharedSyntaxKeyCycle: 11
        hidden: unindexedMemberCycle: 5
        hidden: unmeasuredMemberCycle: 5
        memberCycle: 73
        plainMentionCycle: 62
        plainMentionInCycle: 76
        pluginCycle: 59
        qualifierCycle: 60
        sharedIndexKeyCycle: 67
        sharedSyntaxKeyCycle: 66
        site: a nested type: 117
        site: a type nested in an extension group: 31
        site: a type path in two targets: 292
        site: widens a cycle on both sides: 54
        strayStoredCycle: 68
        unindexedMemberCycle: 68
        unmeasuredMemberCycle: 69
        """

    /// Group (b).
    private static let edgeCounts = """
        aliasDeclaration: 15
        aliasOfEnclosingType: 22
        aliasedReferences: 30
        attributeBesideOtherSites: 17
        attributeMention: 19
        conditionalAliasedReferences: 32
        conditionalExtensionOnly: 13
        conditionalReferences: 19
        conditionalType: 22
        conditionalTypeOnFullLine: 23
        crossModuleUse: 20
        defaultArgument: 20
        enumCase: 33
        extensionHead: 19
        foreignExtension: 32
        foreignExtensionAtHome: 24
        freeFunction: 21
        groupSiblings: 31
        hidden: aliasDeclaration: 19
        hidden: aliasedReferences: 13
        hidden: attributeMention: 7
        hidden: crossModuleUse: 5
        hidden: defaultArgument: 5
        hidden: enumCase: 14
        hidden: extensionHead: 8
        hidden: foreignExtensionAtHome: 9
        hidden: implicitReference: 20
        hidden: inferredMember: 11
        hidden: nestedReferrer: 14
        hidden: pluginEdges: 3
        hidden: qualifierMention: 8
        hidden: sharedSyntaxKey: 10
        hidden: siblingTypes: 5
        hidden: unindexedType: 5
        implicitReference: 26
        inferredMember: 22
        nestedReferrer: 24
        outsideTypeExtension: 24
        partlyConditionalReferences: 21
        plainMention: 24
        plainMentionAndAttribute: 19
        plainMentionAndCase: 22
        pluginEdges: 18
        privateFamilyMember: 26
        qualifierAndDefaultArgument: 27
        qualifierMention: 17
        sharedIndexKey: 27
        sharedSyntaxKey: 28
        siblingTypes: 22
        siblingsNamedAbroad: 21
        site: a nested type: 383
        site: a private type: 35
        site: a shared line: 139
        site: a type nested in an extension group: 14
        site: a type path in two targets: 85
        straySyntaxEdge: 20
        typeInConditionalExtension: 15
        typeInConditionalType: 28
        uncountedConditionalReferences: 16
        unindexedType: 14
        unmeasuredType: 29
        """

    /// Group (d).
    private static let localCounts = """
        aliasedLocal: 52
        hidden: attributeMention: 15
        hidden: defaultArgument: 14
        hidden: enumCase: 9
        hidden: extensionHead: 14
        hidden: implicitReference: 15
        hidden: inferredMember: 24
        hidden: localInExtension: 13
        hidden: localInInitialValue: 14
        hidden: localInMethod: 7
        hidden: localInNestedFunction: 11
        hidden: qualifierMention: 24
        localInExtension: 36
        localInExtensionAbroad: 41
        localInExtensionOfOutsideType: 45
        localInExtensionOfPrivateType: 45
        localInFreeFunction: 49
        localInInitialValue: 46
        localInInitialValueNamedByItsOwner: 47
        localInLineTwin: 39
        localInMethod: 43
        localInMethodOfUnmeasuredOwner: 33
        localInNestedFunction: 36
        localInNestedFunctionNamedByItsOwner: 43
        localMissedByIndex: 48
        localNamedAbroad: 44
        localNamedByItsOwner: 36
        localOfNamedOwner: 43
        localOfUnmeasuredOwner: 53
        localOnTwoTypesRecord: 25
        localsOfOneName: 49
        sharedIndexKey: 25
        siblingTypes: 20
        site: a nested type: 228
        site: a private type: 18
        site: a shared line: 80
        site: a type nested in an extension group: 21
        site: a type path in two targets: 97
        """

    /// Group (a).
    private static let moduleCounts = """
        conditionalImport: 209
        conditionalSystemImport: 49
        halfFedValue: 68
        hidden: pluginImport: 82
        hidden: systemImport: 78
        instability moved by an import of the target: 48
        instability moved by the target's own import: 45
        partlyConditionalImport: 49
        pluginImport: 84
        reexportedModule: 49
        site: a pair of two targets: 254
        site: two pairs of one importer: 21
        strayImport: 50
        strayModuleEdge: 56
        systemImport: 52
        testTargetEdges: 58
        toolchainImport: 43
        unfedValue: 53
        valueBesidePair: 78
        """
}
