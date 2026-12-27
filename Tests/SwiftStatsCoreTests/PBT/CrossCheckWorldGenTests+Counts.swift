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
    /// often: `qualifierCycle`, `plainMentionAndImplicit`, `localsOfOneName`
    /// and an instability that an import of the target moves.
    static let leastShown = """
        cycles: 2635
        edges: 895
        locals: 1702
        modules: 2383
        """
    /// The digests of the first draws' descriptions.
    static let digests: [CrossCheckCause.Group: String] = [
        .cycles: "345ad887c4674c77",
        .edges: "5a39fd32df9c906",
        .locals: "8948acd1a3f38bb6",
        .modules: "ae8d6a61882b5eeb"
    ]
    /// The counts that hang on the causes, by group.
    static let groupCounts: [CrossCheckCause.Group: String] = [
        .cycles: cycleCounts, .edges: edgeCounts, .locals: localCounts, .modules: moduleCounts
    ]

    /// Group (c).
    private static let cycleCounts = """
        aliasCycle: 61
        attributeCycle: 46
        conditionalMemberCycle: 48
        crossModuleCycle: 59
        cycleBesidePlainMention: 66
        hidden: aliasCycle: 27
        hidden: attributeCycle: 13
        hidden: crossModuleCycle: 22
        hidden: memberCycle: 31
        hidden: qualifierCycle: 29
        hidden: sharedIndexKeyCycle: 14
        hidden: sharedSyntaxKeyCycle: 11
        hidden: unindexedMemberCycle: 5
        hidden: unmeasuredMemberCycle: 5
        memberCycle: 62
        plainMentionCycle: 62
        plainMentionInCycle: 66
        pluginCycle: 57
        qualifierCycle: 41
        sharedIndexKeyCycle: 53
        sharedSyntaxKeyCycle: 62
        site: a nested type: 117
        site: a type nested in an extension group: 38
        site: a type path in two targets: 295
        site: widens a cycle on both sides: 49
        strayCycleBesideUnmeasured: 42
        strayStoredCycle: 54
        unindexedMemberCycle: 55
        unmeasuredMemberCycle: 67
        """

    /// Group (b).
    private static let edgeCounts = """
        aliasDeclaration: 26
        aliasOfEnclosingType: 19
        aliasOfExtensionGroup: 7
        aliasedReferences: 23
        attributeBesideOtherSites: 19
        attributeMention: 16
        conditionalAliasedReferences: 23
        conditionalExtensionOnly: 10
        conditionalReferences: 12
        conditionalType: 19
        conditionalTypeOnFullLine: 19
        containerNamesUnmeasuredType: 20
        crossModuleUse: 16
        defaultArgument: 24
        enumCase: 21
        extensionHead: 26
        foreignExtension: 16
        foreignExtensionAtHome: 20
        freeFunction: 14
        groupSiblings: 20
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
        implicitReference: 25
        inferredMember: 22
        namelessConditionalType: 15
        nestedReferrer: 15
        nestedTypeOfNamingType: 17
        outsideTypeExtension: 16
        partlyConditionalReferences: 15
        plainMention: 9
        plainMentionAndAttribute: 24
        plainMentionAndCase: 20
        plainMentionAndImplicit: 19
        plainMentionAndMember: 23
        pluginEdges: 21
        privateFamilyMember: 22
        qualifierAndDefaultArgument: 21
        qualifierMention: 19
        sharedIndexKey: 29
        sharedSyntaxKey: 22
        siblingTypes: 23
        siblingsNamedAbroad: 22
        site: a nested type: 368
        site: a private type: 35
        site: a shared line: 142
        site: a type nested in an extension group: 15
        site: a type path in two targets: 80
        straySyntaxEdge: 18
        typeInConditionalExtension: 23
        typeInConditionalType: 17
        uncountedConditionalReferences: 18
        unindexedType: 16
        unmeasuredType: 29
        unreferencedEdge: 12
        """

    /// Group (d).
    private static let localCounts = """
        aliasedLocal: 36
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
        localBesideNamesakes: 26
        localBesideUnnamedNamesake: 29
        localInExtension: 33
        localInExtensionAbroad: 26
        localInExtensionOfOutsideType: 35
        localInExtensionOfPrivateType: 27
        localInFreeFunction: 31
        localInInitialValue: 39
        localInInitialValueNamedByItsOwner: 23
        localInLineTwin: 37
        localInLocalType: 35
        localInMethod: 44
        localInMethodOfPrivateType: 35
        localInMethodOfUnmeasuredOwner: 38
        localInNestedFunction: 27
        localInNestedFunctionNamedByItsOwner: 47
        localMissedByIndex: 44
        localNamedAbroad: 27
        localNamedByItsOwner: 45
        localOfNamedOwner: 43
        localOfUnmeasuredOwner: 35
        localOnTwoTypesRecord: 42
        localsOfOneName: 49
        sharedIndexKey: 25
        siblingTypes: 20
        site: a nested type: 242
        site: a private type: 20
        site: a shared line: 80
        site: a type nested in an extension group: 20
        site: a type path in two targets: 99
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
