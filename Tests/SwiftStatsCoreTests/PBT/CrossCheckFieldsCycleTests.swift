//
//  CrossCheckFieldsCycleTests.swift
//  SwiftStatsCoreTests
//
//  Hand-worked cycles and endpoints for `CrossCheckFieldsModel` (M7b
//  design §6.2.5, §6.6, §6.7).
//

@testable import SwiftStatsCore
import Testing

/// The fields model agrees with hand-worked cycles and endpoints (design
/// D12: a reference has examples of its own).
@Suite("Cross-check fields model: cycles and endpoints")
struct CrossCheckFieldsCycleTests {
    private typealias Facts = CrossCheckReference.Facts
    private typealias Key = CrossCheckReference.Key
    private typealias Model = CrossCheckFieldsModel
    private typealias Samples = CrossCheckFieldsSamples

    /// Who holds a key, and what its endpoint should say of them.
    struct Holders: Sendable, CustomTestStringConvertible {
        /// The functions the syntax types are local to, "" for a type that
        /// isn't local.
        let functions: [String]
        /// How many USRs there are.
        let usrs: Int
        /// The endpoint's `localTo`.
        let localTo: String?
        /// The endpoint's `sharedBy`.
        let sharedBy: Int?

        /// The holders, in a test's name.
        var testDescription: String {
            "syntax types in \(functions), \(usrs) USRs"
        }
    }

    /// Each way a key is held: by one side or both, once or several times.
    static let holders = [
        Holders(functions: ["run"], usrs: 1, localTo: "run", sharedBy: nil),
        Holders(functions: ["run"], usrs: 2, localTo: "run", sharedBy: 2),
        Holders(functions: [""], usrs: 1, localTo: nil, sharedBy: nil),
        Holders(functions: ["", "run"], usrs: 1, localTo: nil, sharedBy: 2),
        Holders(functions: ["run", "walk"], usrs: 3, localTo: nil, sharedBy: 3),
        Holders(functions: ["", "run", "walk"], usrs: 2, localTo: nil, sharedBy: 3),
        Holders(functions: [], usrs: 1, localTo: nil, sharedBy: nil),
        Holders(functions: [], usrs: 2, localTo: nil, sharedBy: 2)
    ]

    /// A cycle's item.
    private static func cycle(
        _ side: String,
        _ members: [Model.Endpoint],
        overlapping: [[Model.Endpoint]]
    ) -> Model.Item {
        .init(family: "cycles", side: side, fields: [
            "members": .endpoints(members), "overlapping": .cycles(overlapping)
        ])
    }

    /// Facts with the index cycles `index`, numbered from 1, and the
    /// syntax cycles `syntax`, none of whose types is local.
    private static func cycleFacts(index: [[Key]], syntax: [[Key]]) -> Facts {
        var facts = Facts()
        facts.targets = Samples.targets
        facts.indexTypes = index.enumerated().flatMap { place, members in
            members.map { key in
                .init(key: key, usr: "s:\(place).\(key.typePath)", cycle: place + 1)
            }
        }
        facts.syntaxCycles = syntax.map { members in members.map { Samples.identity($0, in: "") } }
        return facts
    }

    /// `Core`'s keys of `paths`.
    private static func keys(_ paths: [String]) -> [Key] {
        paths.map { Samples.key("Core", $0) }
    }

    /// `Core`'s endpoints of `paths`.
    private static func ends(_ paths: [String]) -> [Model.Endpoint] {
        paths.map { Samples.end("Core", $0) }
    }

    /// One group joins `A B E`, `B C`, `C D` and `D F`, side by side in
    /// turn, the larger syntax cycle first by its first member; `P Q` is on
    /// both sides; `X Y` crosses modules, alone; and the cycle of two test
    /// types isn't compared.
    @Test("a cycle lists the other side's cycles of its whole overlap group, and an equal one is no item")
    func overlapGroups() {
        var facts = Self.cycleFacts(
            index: [
                Self.keys(["C", "B"]), Self.keys(["F", "D"]), Self.keys(["P", "Q"]),
                [Samples.key("Ext", "X"), Samples.key("Core", "Y")]
            ],
            syntax: [
                Self.keys(["D", "C"]), Self.keys(["E", "B", "A"]), Self.keys(["Q", "P"]),
                [Samples.key("CoreTests", "Helper"), Samples.key("CoreTests", "Stub")]
            ]
        )
        facts.indexTypes.append(.init(key: Samples.key("Core", "Single"), usr: "s:Single", cycle: nil))
        let onIndex = [Self.ends(["B", "C"]), Self.ends(["D", "F"])]
        let onSyntax = [Self.ends(["A", "B", "E"]), Self.ends(["C", "D"])]

        #expect(Samples.gives(facts, family: "cycles", [
            Self.cycle("index", onIndex[0], overlapping: onSyntax),
            Self.cycle("index", onIndex[1], overlapping: onSyntax),
            Self.cycle("syntax", onSyntax[0], overlapping: onIndex),
            Self.cycle("syntax", onSyntax[1], overlapping: onIndex),
            Self.cycle("index", [Samples.end("Core", "Y"), Samples.end("Ext", "X")], overlapping: [])
        ]))
    }

    /// `K L` is on both sides and `L` is in a second index cycle, under its
    /// other USR: that one alone is an item, and it overlaps `K L`.
    @Test("a matched cycle is still listed as overlapping")
    func matchedInGroup() {
        let facts = Self.cycleFacts(
            index: [Self.keys(["K", "L"]), Self.keys(["L", "M"])],
            syntax: [Self.keys(["K", "L"])]
        )

        #expect(Samples.gives(facts, family: "cycles", [
            Self.cycle(
                "index",
                [Samples.shared("L"), Samples.end("Core", "M")],
                overlapping: [[Samples.end("Core", "K"), Samples.shared("L")]]
            )
        ]))
    }

    /// Every syntax cycle starts at `Bolt`: the two of two members come
    /// first, by the second one, then the one of three, though `Moa` comes
    /// before `Zed`. And `Fable` comes before a decomposed `Écho`, as NFC
    /// puts `É` after `F`.
    @Test("members are in key order, and overlapping cycles by first member, size and members")
    func cycleOrder() {
        let facts = Self.cycleFacts(
            index: [Self.keys(["E\u{301}cho", "Fable", "Bolt"])],
            syntax: [
                Self.keys(["Nut", "Moa", "Bolt"]), Self.keys(["Bolt", "Zoo"]), Self.keys(["Zed", "Bolt"])
            ]
        )
        let onIndex = [Self.ends(["Bolt", "Fable", "E\u{301}cho"])]
        let onSyntax = [Self.ends(["Bolt", "Zed"]), Self.ends(["Bolt", "Zoo"]), Self.ends(["Bolt", "Moa", "Nut"])]

        #expect(Samples.gives(facts, family: "cycles", [
            Self.cycle("index", onIndex[0], overlapping: onSyntax),
            Self.cycle("syntax", onSyntax[0], overlapping: onIndex),
            Self.cycle("syntax", onSyntax[1], overlapping: onIndex),
            Self.cycle("syntax", onSyntax[2], overlapping: onIndex)
        ]))
    }

    @Test("an endpoint is local when one syntax type holds it, and shared by the larger number", arguments: holders)
    func endpoints(_ holders: Holders) {
        let held = Samples.key("Core", "Box")
        var facts = Facts()
        facts.syntaxTypes = holders.functions.map { Samples.syntaxType(Samples.identity(held, in: $0)) }
        facts.indexTypes = (0..<holders.usrs).map { .init(key: held, usr: "s:\($0)", cycle: nil) }

        #expect(CrossCheckFieldsModelRun(facts: facts).endpoint(held) == .init(
            module: "Core",
            typePath: "Box",
            typeFile: "",
            kindClass: "nominal",
            localTo: holders.localTo,
            sharedBy: holders.sharedBy
        ))
    }

    /// One path, four keys: in no file, in a file, in another module and an
    /// extension group. Each has one holder, so none is shared.
    @Test("a file, a module and a group keep keys of one path apart")
    func distinctKeys() {
        let keys = [
            Samples.key("Core", "Box"),
            Key(module: "Core", typePath: "Box", typeFile: "Box.swift", isGroup: false),
            Samples.key("Ext", "Box"),
            Key(module: "Core", typePath: "Box", typeFile: "", isGroup: true)
        ]
        var facts = Facts()
        facts.syntaxTypes = keys.map { Samples.syntaxType(Samples.identity($0, in: "")) }
        let ends = keys.map { CrossCheckFieldsModelRun(facts: facts).endpoint($0) }

        #expect(ends.map(\.parts) == [
            ["Core", "Box", "", "nominal", ""], ["Core", "Box", "Box.swift", "nominal", ""],
            ["Ext", "Box", "", "nominal", ""], ["Core", "Box", "", "extensionGroup", ""]
        ])
        #expect(ends.allSatisfy { $0.sharedBy == nil })
    }

    /// The order's parts write both alike, so an equality read off them
    /// alone would let a tally tell the two apart by their hashes or not at
    /// all.
    @Test("an endpoint with an empty local function isn't one without a local function")
    func emptyLocalFunction() {
        let plain = Samples.end("Core", "Box")
        let empty = Model.Endpoint(
            module: "Core",
            typePath: "Box",
            typeFile: "",
            kindClass: "nominal",
            localTo: "",
            sharedBy: nil
        )

        #expect(plain != empty)
        #expect(plain.parts == empty.parts)
    }
}
