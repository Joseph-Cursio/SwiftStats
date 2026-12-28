//
//  CrossCheckCausesTests+LocalNames.swift
//  SwiftStatsCoreTests
//
//  The entries about local types of one name in two functions, worked by hand
//  on `CrossCheckWorld.sample`: `Local` in two functions of `Desk`, or in two
//  free ones for the cycles. Where both sides name the functions, each is an
//  item of its own that names its one; else the two are one item that names
//  neither. `Desk` is alone with its key in either case. `localsOfOneName` is
//  in `+Locals`.
//

@testable import SwiftStatsCore

extension CrossCheckCausesTests {
    /// Two local types of one name, and cycles of them.
    static let localNameExamples = [
        inTwo("localsOfSubscripts", local("Desk.func first0()", "Desk.func second1()"), .localTypePlacement),
        inTwo(
            "localsOfNamedAndUnnamedFunction", local("Desk.func run0()", "Desk.func run1()"), .localTypePlacement
        ),
        inTwo("localsOfNestedFunctions", local("Desk.func run0()", "func inner1()"), .localTypePlacement),
        inTwo("localsOfUnnamedFunctions", ["Core/Local"], .identityShared),
        inTwo("localsOfUnnamedNestedFunction", ["Core/Local"], .identityShared),
        inTwo("localsOfInitialValues", ["Core/Local"], .identityShared),
        // One syntax type of two USRs: an item still names its function.
        inTwo("localsOfOneFunction", local("Desk.func run0()"), .identityShared),
        Example("localsNamedByTheirOwner", "Core/Desk", [
            "edges index Core/Desk > Core/Local in Core::Desk.func run0(): nestingFamily",
            "edges index Core/Desk > Core/Local in Core::Desk.func run1(): nestingFamily",
            "referrers index Core/Local in Core::Desk.func run0() > Core/Desk: nestingFamily",
            "referrers index Core/Local in Core::Desk.func run1() > Core/Desk: nestingFamily"
        ]),
        Example("unnamedLocalsNamedByTheirOwner", "Core/Desk", [
            "edges index Core/Desk > Core/Local: identityShared",
            "referrers index Core/Local > Core/Desk: identityShared"
        ]),
        Example("cyclesOfLocals", "Text > Core/Lamp", ["run0", "walk1"].flatMap { run in
            let pair = ["Local", "Mate"].map { "Core/\($0) in Core::func \(run)()" }
            return cycle(pair, .unclassified)
                + pair.map { "referrers index \($0) > record:Core::func \(run)(): ownerlessReferrer" }
        }),
        Example("cyclesOfUnnamedLocals", "Text > Core/Lamp", cycle(["Core/Local", "Core/Mate"], .identityShared) + [
            "referrers index Core/Local > record:Core::func run0(): identityShared",
            "referrers index Core/Local > record:Core::func walk1(): identityShared",
            "referrers index Core/Mate > record:Core::func run0(): identityShared",
            "referrers index Core/Mate > record:Core::func walk1(): identityShared"
        ])
    ]

    /// The labels of `Core`'s `Local` in each of `functions`.
    private static func local(_ functions: String...) -> [String] {
        functions.map { "Core/Local in Core::\($0)" }
    }

    /// `entry` in `Desk`, whose own edge is explained, with the properties of
    /// the local types `labels`, of `kind`.
    private static func inTwo(_ entry: String, _ labels: [String], _ kind: CrossCheckKind) -> Example {
        Example(entry, "Core/Desk > Core/Lamp", [
            "edges index Core/Desk > Core/Lamp: localTypePlacement",
            "referrers index Core/Lamp > Core/Desk: localTypePlacement"
        ] + labels.flatMap { stored($0, kind) })
    }

    /// The items of two local types, `pair`, that name each other: the cycle,
    /// its two edges and their referrers, of `kind`.
    private static func cycle(_ pair: [String], _ kind: CrossCheckKind) -> [String] {
        ["cycles syntax \(pair[0]) > \(pair[1]): \(kind.rawValue)"]
            + [pair, Array(pair.reversed())].flatMap { edge("syntax", $0[0], $0[1], kind) }
    }

    /// An edge on one side and its referrer, both of `kind`.
    private static func edge(
        _ side: String,
        _ source: String,
        _ target: String,
        _ kind: CrossCheckKind
    ) -> [String] {
        [
            "edges \(side) \(source) > \(target): \(kind.rawValue)",
            "referrers \(side) \(target) > \(source): \(kind.rawValue)"
        ]
    }
}
