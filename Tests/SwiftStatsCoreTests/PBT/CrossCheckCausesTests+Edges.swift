//
//  CrossCheckCausesTests+Edges.swift
//  SwiftStatsCoreTests
//
//  Family group (b)'s entries, worked by hand on `CrossCheckWorld.sample`.
//  A referrer's key has the referenced type first.
//

extension CrossCheckCausesTests {
    /// Edges told apart by how their references are written.
    static let edgeExamples = [
        fromDesk("qualifierMention", "index", "qualifierReference"),
        fromDesk("defaultArgument", "index", "signatureExpression"),
        fromDesk("extensionHead", "index", "signatureExpression"),
        fromDesk("attributeMention", "index", "attributeName"),
        fromDesk("inferredMember", "index", "inferredReceiver"),
        fromDesk("enumCase", "index", "implicitMemberCase"),
        fromDesk("implicitReference", "index", "implicitOnly"),
        fromDesk("plainMention", "index", "unclassified"),
        fromDesk("plainMentionAndCase", "index", "unclassified"),
        fromDesk("plainMentionAndAttribute", "index", "unclassified"),
        fromDesk("plainMentionAndMember", "index", "unclassified"),
        fromDesk("plainMentionAndImplicit", "index", "unclassified"),
        fromDesk("qualifierAndDefaultArgument", "index", "signatureExpression"),
        fromDesk("attributeBesideOtherSites", "index", "attributeName"),
        fromDesk("aliasedReferences", "syntax", "typealiasExpansion"),
        fromDesk("aliasDeclaration", "syntax", "typealiasExpansion"),
        fromDesk("conditionalReferences", "syntax", "buildConfiguration"),
        fromDesk("conditionalAliasedReferences", "syntax", "typealiasExpansion"),
        fromDesk("partlyConditionalReferences", "syntax", "unclassified"),
        fromDesk("uncountedConditionalReferences", "syntax", "unclassified"),
        fromDesk("straySyntaxEdge", "syntax", "unclassified"),
        fromDesk("unreferencedEdge", "syntax", "unclassified")
    ]

    /// Edges on one side because of the type they lead to.
    static let endExamples = [
        fromDesk("conditionalType", "syntax", "buildConfiguration"),
        fromDesk("conditionalTypeOnFullLine", "syntax", "buildConfiguration"),
        fromDesk("conditionalExtensionOnly", "syntax", "noIndexValue"),
        fromDesk("unindexedType", "syntax", "noIndexValue"),
        fromDesk("unmeasuredType", "index", "noSyntaxValue"),
        fromDesk("sharedSyntaxKey", "syntax", "identityShared"),
        fromDesk("sharedIndexKey", "index", "identityShared"),
        Example("pluginEdges", "Gen/Tool > Gen/Kit", [
            "edges syntax Gen/Tool > Gen/Kit: pluginTarget",
            "referrers syntax Gen/Kit > Gen/Tool: pluginTarget"
        ])
    ]

    /// Edges and referrers credited to another type, or to none.
    static let placementExamples = [
        Example("crossModuleUse", "App/Crate > Core/Desk", ["edges index App/Crate > Core/Desk: crossModule"]),
        // Two types of one path: another target's, so not one family.
        Example("crossModuleUse", "App/Desk > Core/Desk", ["edges index App/Desk > Core/Desk: crossModule"]),
        Example("foreignExtension", "Core/Desk > Ext/Cup", [
            "edges index Core/Desk > Ext/Cup: crossModule",
            "edges syntax Ext/Desk+ > Ext/Cup: extensionPlacement",
            "referrers index Ext/Cup > Core/Desk: crossModule",
            "referrers syntax Ext/Cup > Ext/Desk+: extensionPlacement"
        ]),
        // Ext's code names Core's type: no referrer of Core's own.
        Example("foreignExtensionAtHome", "Core/Desk > Core/Lamp", [
            "edges index Core/Desk > Core/Lamp: extensionPlacement"
        ]),
        Example("outsideTypeExtension", "String > Core/Lamp", [
            "edges syntax Core/String+ > Core/Lamp: extensionPlacement",
            "referrers syntax Core/Lamp > Core/String+: extensionPlacement",
            "referrers index Core/Lamp > type:Outside|String|: ownerlessReferrer"
        ]),
        Example("siblingTypes", "Core/Outer.Left > Core/Outer.Right", [
            "edges index Core/Outer.Left > Core/Outer.Right: nestingFamily",
            "referrers index Core/Outer.Right > Core/Outer.Left: nestingFamily"
        ]),
        Example("siblingsNamedAbroad", "Core/Outer.Left > Core/Outer.Right", [
            "edges index Core/Outer.Left > Core/Outer.Right: nestingFamily",
            "referrers index Core/Outer.Right > Core/Outer.Left: nestingFamily"
        ]),
        Example("groupSiblings", "Core/Lamp", [
            "edges index Ext/Lamp.Note > Ext/Lamp.Tag: nestingFamily",
            "referrers index Ext/Lamp.Tag > Ext/Lamp.Note: nestingFamily"
        ]),
        Example("nestedReferrer", "Core/Outer > Core/Outer.Left", [
            "referrers index Core/Outer.Left > Core/Outer: nestingFamily"
        ]),
        Example("freeFunction", "trace > Core/Lamp", [
            "referrers index Core/Lamp > record:Core::func trace0(): ownerlessReferrer"
        ]),
        Example("containerNamesUnmeasuredType", "trace > Core/Lamp", [
            "referrers index Core/Unread > record:Core::func trace0(): noSyntaxValue"
        ])
    ]

    /// Edges of a nested type, told by what is around it.
    static let enclosingExamples = [
        Example("privateFamilyMember", "Core/Outer > Core/Outer.Left", [
            "edges index Core/Outer.Veiled@Sources/Core/Outer.swift > Core/Outer.Left: nestingFamily",
            "referrers index Core/Outer.Left > Core/Outer.Veiled@Sources/Core/Outer.swift: nestingFamily"
        ]),
        // Both sides have Sender to Lamp, the alias's own mention.
        Example("aliasOfEnclosingType", "unused > Core/Lamp", [
            "edges syntax Core/Sender.Part > Core/Lamp: typealiasExpansion",
            "referrers syntax Core/Lamp > Core/Sender.Part: typealiasExpansion"
        ]),
        // Both sides have Sender to Lamp here too.
        Example("nestedTypeOfNamingType", "unused > Core/Lamp", [
            "edges syntax Core/Sender.Part > Core/Lamp: unclassified",
            "referrers syntax Core/Lamp > Core/Sender.Part: unclassified"
        ]),
        Example("aliasOfExtensionGroup", "unused > Core/Lamp", [
            "edges syntax Core/Bundle+ > Core/Lamp: extensionPlacement",
            "edges syntax Core/Bundle.Slot > Core/Lamp: unclassified",
            "referrers index Core/Lamp > type:Core|Bundle|: ownerlessReferrer",
            "referrers syntax Core/Lamp > Core/Bundle+: extensionPlacement",
            "referrers syntax Core/Lamp > Core/Bundle.Slot: unclassified"
        ]),
        Example("typeInConditionalType", "unused > Core/Lamp", [
            "edges syntax Core/Gate.Latch > Core/Lamp: buildConfiguration",
            "referrers syntax Core/Lamp > Core/Gate.Latch: buildConfiguration"
        ]),
        Example("typeInConditionalExtension", "unused > Core/Lamp", [
            "edges syntax Core/Frame.Nail > Core/Lamp: buildConfiguration",
            "referrers syntax Core/Lamp > Core/Frame.Nail: buildConfiguration"
        ]),
        // The type's path is empty.
        Example("namelessConditionalType", "unused > Core/Lamp", [
            "edges syntax Core/ > Core/Lamp: buildConfiguration",
            "referrers syntax Core/Lamp > Core/: buildConfiguration"
        ])
    ]

    /// `entry` between two types that have nothing else, `Desk` and `Lamp`:
    /// an edge on `side` and the referrer it implies, both of `kind`.
    private static func fromDesk(_ entry: String, _ side: String, _ kind: String) -> Example {
        Example(entry, "Core/Desk > Core/Lamp", [
            "edges \(side) Core/Desk > Core/Lamp: \(kind)",
            "referrers \(side) Core/Lamp > Core/Desk: \(kind)"
        ])
    }
}
