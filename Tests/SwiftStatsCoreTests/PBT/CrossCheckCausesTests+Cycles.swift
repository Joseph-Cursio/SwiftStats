//
//  CrossCheckCausesTests+Cycles.swift
//  SwiftStatsCoreTests
//
//  Family group (c)'s entries, worked by hand on `CrossCheckWorld.sample`,
//  whose path is `Alpha` to `Beta` to `Gamma`: each entry leads from
//  `Gamma` back to `Alpha`.
//

extension CrossCheckCausesTests {
    /// The sample's path, from its last type to its first.
    private static let path = "Core/Gamma > Core/Alpha"

    /// Cycles.
    static let cycleExamples = [
        closing("qualifierCycle", "index", "qualifierReference"),
        closing("attributeCycle", "index", "attributeName"),
        closing("memberCycle", "index", "inferredReceiver"),
        closing("aliasCycle", "syntax", "typealiasExpansion"),
        through("conditionalMemberCycle", "Guarded", "syntax", "buildConfiguration"),
        through("unindexedMemberCycle", "Skipped", "syntax", "noIndexValue"),
        through("unmeasuredMemberCycle", "Unread", "index", "noSyntaxValue"),
        // By their keys both sides hold every edge.
        Example("sharedSyntaxKeyCycle", path, [
            "cycles index Core/Alpha > Core/Beta > Core/Gamma > Core/Shared: identityShared"
        ]),
        Example("sharedIndexKeyCycle", path, [
            "cycles syntax Core/Alpha > Core/Beta > Core/Double > Core/Gamma: identityShared"
        ]),
        // `Partner` names Alpha from its own target: no referrer of Core's.
        Example("crossModuleCycle", path, [
            "cycles index Core/Alpha > Core/Beta > Core/Gamma > Ext/Partner: crossModuleCycle",
            "edges index Core/Gamma > Ext/Partner: crossModule",
            "edges index Ext/Partner > Core/Alpha: crossModule",
            "edges syntax Ext/Gamma+ > Ext/Partner: extensionPlacement",
            "referrers index Ext/Partner > Core/Gamma: crossModule",
            "referrers syntax Ext/Partner > Ext/Gamma+: extensionPlacement"
        ]),
        Example("pluginCycle", "Gen", [
            "cycles syntax Gen/Plan > Gen/Runner: pluginTarget",
            "edges syntax Gen/Plan > Gen/Runner: pluginTarget",
            "edges syntax Gen/Runner > Gen/Plan: pluginTarget",
            "referrers syntax Gen/Plan > Gen/Runner: pluginTarget",
            "referrers syntax Gen/Runner > Gen/Plan: pluginTarget"
        ]),
        closing("plainMentionCycle", "index", "unclassified"),
        Example("plainMentionInCycle", path, [
            "cycles index Core/Alpha > Core/Beta > Core/Gamma: unclassified",
            "edges index Core/Gamma > Core/Alpha: inferredReceiver",
            "edges index Core/Alpha > Core/Gamma: unclassified",
            "referrers index Core/Alpha > Core/Gamma: inferredReceiver",
            "referrers index Core/Gamma > Core/Alpha: unclassified"
        ]),
        Example("cycleBesidePlainMention", path, [
            "cycles index Core/Alpha > Core/Beta > Core/Gamma: inferredReceiver",
            "edges index Core/Gamma > Core/Alpha: inferredReceiver",
            "edges index Core/Gamma > Core/Aside: unclassified",
            "referrers index Core/Alpha > Core/Gamma: inferredReceiver",
            "referrers index Core/Aside > Core/Gamma: unclassified"
        ]),
        Example("strayStoredCycle", path, [
            "cycles index Core/Alpha > Core/Beta > Core/Gamma: unclassified",
            "cycles syntax Core/Alpha > Core/Gamma: unclassified",
            "edges index Core/Gamma > Core/Alpha: inferredReceiver",
            "referrers index Core/Alpha > Core/Gamma: inferredReceiver"
        ]),
        Example("strayCycleBesideUnmeasured", path, [
            "cycles index Core/Alpha > Core/Beta > Core/Gamma > Core/Unread: unclassified",
            "cycles syntax Core/Alpha > Core/Gamma: unclassified",
            "edges index Core/Gamma > Core/Unread: noSyntaxValue",
            "edges index Core/Unread > Core/Alpha: noSyntaxValue",
            "referrers index Core/Alpha > Core/Unread: noSyntaxValue",
            "referrers index Core/Unread > Core/Gamma: noSyntaxValue"
        ])
    ]

    /// `entry` as one edge of `kind` on `side`, from Gamma to Alpha.
    private static func closing(_ entry: String, _ side: String, _ kind: String) -> Example {
        Example(entry, path, [
            "cycles \(side) Core/Alpha > Core/Beta > Core/Gamma: \(kind)",
            "edges \(side) Core/Gamma > Core/Alpha: \(kind)",
            "referrers \(side) Core/Alpha > Core/Gamma: \(kind)"
        ])
    }

    /// `entry` as two edges of `kind` on `side`, through the type `member`,
    /// which that side alone has.
    private static func through(_ entry: String, _ member: String, _ side: String, _ kind: String) -> Example {
        Example(entry, path, [
            "cycles \(side) Core/Alpha > Core/Beta > Core/Gamma > Core/\(member): \(kind)",
            "edges \(side) Core/Gamma > Core/\(member): \(kind)",
            "edges \(side) Core/\(member) > Core/Alpha: \(kind)",
            "referrers \(side) Core/\(member) > Core/Gamma: \(kind)",
            "referrers \(side) Core/Alpha > Core/\(member): \(kind)"
        ])
    }
}
