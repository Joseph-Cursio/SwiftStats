//
//  CrossCheckCausesTests+Locals.swift
//  SwiftStatsCoreTests
//
//  Family group (d)'s entries, worked by hand on `CrossCheckWorld.sample`:
//  a local type `Local` in `Desk`, or in the type or function its entry is
//  about, with a stored property of the type `Lamp`. An item names the
//  function of a local type that shares its key with no other. `+LocalNames`
//  has the other entries about two of one name.
//

@testable import SwiftStatsCore

extension CrossCheckCausesTests {
    /// Local types.
    static let localExamples = [
        inDesk("localInMethod", localTo: "func run0()"),
        inDesk("localInInitialValue", localTo: "value"),
        Example("localInNestedFunction", "Core/Desk > Core/Lamp", inType("Core/Desk", localTo: "Core::func inner1()")),
        Example("localInLocalType", "Core/Desk > Core/Lamp", [
            "edges index Core/Desk > Core/Lamp: localTypePlacement",
            "edges syntax Core/Local.Deep in Core::func inner1() > Core/Lamp: localTypePlacement",
            "referrers index Core/Lamp > Core/Desk: localTypePlacement",
            "referrers syntax Core/Lamp > Core/Local.Deep in Core::func inner1(): localTypePlacement"
        ]),
        inDesk("localInExtension", localTo: "value"),
        inDesk("localNamedAbroad", localTo: "func run0()"),
        inDesk("aliasedLocal", localTo: "func run0()"),
        // Both sides have Alpha to Beta.
        Example("localOfNamedOwner", "Core/Alpha > Core/Beta", [
            "edges syntax Core/Local in Core::Alpha.func run0() > Core/Beta: localTypePlacement",
            "referrers syntax Core/Beta > Core/Local in Core::Alpha.func run0(): localTypePlacement"
        ]),
        // Both sides name the two methods.
        Example("localsOfOneName", "Core/Desk > Core/Lamp", [
            "edges index Core/Desk > Core/Lamp: localTypePlacement",
            "edges syntax Core/Local in Core::Desk.func run0() > Core/Lamp: localTypePlacement",
            "edges syntax Core/Local in Core::Desk.func walk1() > Core/Lamp: localTypePlacement",
            "referrers index Core/Lamp > Core/Desk: localTypePlacement",
            "referrers syntax Core/Lamp > Core/Local in Core::Desk.func run0(): localTypePlacement",
            "referrers syntax Core/Lamp > Core/Local in Core::Desk.func walk1(): localTypePlacement"
        ]),
        Example("localOfUnmeasuredOwner", "Core/Desk > Core/Lamp", [
            "edges index Core/Desk > Core/Lamp: noSyntaxValue",
            "edges syntax Core/Local in Core::func inner1() > Core/Lamp: unclassified",
            "referrers index Core/Lamp > Core/Desk: noSyntaxValue",
            "referrers syntax Core/Lamp > Core/Local in Core::func inner1(): unclassified"
        ]),
        Example("localInMethodOfUnmeasuredOwner", "Core/Desk > Core/Lamp", [
            "edges index Core/Desk > Core/Lamp: noSyntaxValue",
            "edges syntax Core/Local in Core::Desk.func run0() > Core/Lamp: localTypePlacement",
            "referrers index Core/Lamp > Core/Desk: noSyntaxValue",
            "referrers syntax Core/Lamp > Core/Local in Core::Desk.func run0(): localTypePlacement"
        ]),
        Example("localMissedByIndex", "Core/Desk > Core/Lamp", [
            "edges syntax Core/Local in Core::Desk.func run0() > Core/Lamp: unclassified",
            "referrers syntax Core/Lamp > Core/Local in Core::Desk.func run0(): unclassified"
        ]),
        Example("localNamedByItsOwner", "Core/Desk", [
            "edges index Core/Desk > Core/Local in Core::Desk.func run0(): nestingFamily",
            "referrers index Core/Local in Core::Desk.func run0() > Core/Desk: nestingFamily"
        ]),
        Example("localInNestedFunctionNamedByItsOwner", "Core/Desk", [
            "edges index Core/Desk > Core/Local in Core::func inner1(): nestingFamily",
            "referrers index Core/Local in Core::func inner1() > Core/Desk: nestingFamily"
        ]),
        Example("localInInitialValueNamedByItsOwner", "Core/Desk", [
            "edges index Core/Desk > Core/Local in Core::Desk.value: nestingFamily",
            "referrers index Core/Local in Core::Desk.value > Core/Desk: nestingFamily"
        ]),
        Example("localInFreeFunction", "trace > Core/Lamp", [
            "edges syntax Core/Local in Core::func trace0() > Core/Lamp: unclassified",
            "referrers index Core/Lamp > record:Core::func trace0(): ownerlessReferrer",
            "referrers syntax Core/Lamp > Core/Local in Core::func trace0(): unclassified"
        ]),
        // Core's extension of Cup is code of Lamp's own target.
        Example("localInExtensionAbroad", "Ext/Cup > Core/Lamp", [
            "edges index Ext/Cup > Core/Lamp: crossModule",
            "edges syntax Core/Local in Core::Cup.value > Core/Lamp: unclassified",
            "referrers index Core/Lamp > Ext/Cup: crossModule",
            "referrers syntax Core/Lamp > Core/Local in Core::Cup.value: unclassified"
        ]),
        Example("localInMethodOfPrivateType", "unused > Core/Lamp", inType(
            "Core/Quill@Sources/Core/Nib.swift", localTo: "Core::Quill.func run0()"
        )),
        Example("localInExtensionOfPrivateType", "unused > Core/Lamp", inType(
            "Core/Quill@Sources/Core/Nib.swift", localTo: "Core::Quill.value @ Sources/Core/Nib.swift"
        )),
        Example("localInExtensionOfOutsideType", "unused > Core/Lamp", [
            "edges syntax Core/Local in Core::Scratch.value > Core/Lamp: unclassified",
            "referrers index Core/Lamp > type:Outside|Scratch|: ownerlessReferrer",
            "referrers syntax Core/Lamp > Core/Local in Core::Scratch.value: unclassified"
        ]),
        Example("localInLineTwin", "unused > Core/Lamp", inType("Core/Two.Pair", localTo: "Core::Two.Pair.value")),
        // Both sides name the function its namesake is in.
        Example("localBesideNamesakes", "unused > Core/Lamp", inType("Core/Quill", localTo: "Core::Quill.value")),
        // The function's Quill has the type's key.
        Example("localBesideUnnamedNamesake", "unused > Core/Lamp", [
            "edges index Core/Quill > Core/Lamp: identityShared",
            "edges syntax Core/Local in Core::Quill.value > Core/Lamp: localTypePlacement",
            "referrers index Core/Lamp > Core/Quill: identityShared",
            "referrers syntax Core/Lamp > Core/Local in Core::Quill.value: localTypePlacement"
        ]),
        Example("localOnTwoTypesRecord", "unused > Core/Lamp", [
            "edges index Core/Quill@Sources/Core/Quills.swift > Core/Lamp: unclassified",
            "edges syntax Core/Local in Core::func inner1() > Core/Lamp: unclassified",
            "referrers index Core/Lamp > Core/Quill@Sources/Core/Quills.swift: unclassified",
            "referrers syntax Core/Lamp > Core/Local in Core::func inner1(): unclassified"
        ])
    ]

    /// `entry` in `Desk`, the local type in the member `localTo`.
    private static func inDesk(_ entry: String, localTo: String) -> Example {
        Example(entry, "Core/Desk > Core/Lamp", inType("Core/Desk", localTo: "Core::Desk.\(localTo)"))
    }

    /// The four items of a local type of the function `localTo` in `owner`.
    static func inType(_ owner: String, localTo: String) -> [String] {
        [
            "edges index \(owner) > Core/Lamp: localTypePlacement",
            "referrers index Core/Lamp > \(owner): localTypePlacement"
        ] + stored("Core/Local in \(localTo)", .localTypePlacement)
    }

    /// The two items of the property of the local type `label`, of `kind`.
    static func stored(_ label: String, _ kind: CrossCheckKind) -> [String] {
        [
            "edges syntax \(label) > Core/Lamp: \(kind.rawValue)",
            "referrers syntax Core/Lamp > \(label): \(kind.rawValue)"
        ]
    }
}
