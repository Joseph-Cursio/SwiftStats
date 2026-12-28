//
//  CrossCheckTests+NamedLocals.swift
//  SwiftStatsCoreTests
//
//  Local types of one name whose function both sides name (M7b, design
//  §3.5, issue 146): the syntax type each USR is, read from the USRs the
//  function records hold, and the cross-check of two such types. The USRs
//  are the compiler's, from a real build.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckTests {
    /// Local types of one name, the USRs of the functions, and which types
    /// are told apart.
    struct NamedLocals: CustomTestStringConvertible {
        /// What the case is.
        let testDescription: String
        /// Each function record's key and USR.
        let functions: [(key: String, usr: String?)]
        /// The functions the syntax side has a `Pad` in.
        let syntax: [String]
        /// The `Pad` rows' USRs, each with the function of the syntax type
        /// it is; nil when it isn't told apart.
        let rows: [(usr: String, function: String?)]
    }

    /// The method `first()` of `Host`.
    private static let first = (key: "Kit::Host::func first() -> Int", usr: "s:3Kit4HostV5firstSiyF" as String?)
    /// The method `nested()` of `Host`.
    private static let outer = (key: "Kit::Host::func nested() -> Int", usr: "s:3Kit4HostV6nestedSiyF" as String?)
    /// The function `inner()` in `nested()`.
    private static let inner = (
        key: "Kit::Host::func nested() -> Int / func inner() -> Int",
        usr: "s:3Kit4HostV6nestedSiyF5innerL_SiyF" as String?
    )

    /// One case for each way a type's USR can name its function or not.
    static let namedLocals = [
        NamedLocals(
            testDescription: "two functions",
            functions: [first, outer],
            syntax: [first.key, outer.key],
            rows: [
                ("s:3Kit4HostV5firstSiyF3PadL_V", first.key), ("s:3Kit4HostV6nestedSiyF3PadL_V", outer.key)
            ]
        ),
        NamedLocals(
            testDescription: "a function, a closure in one nested in it",
            functions: [outer, inner],
            syntax: [outer.key, inner.key],
            rows: [
                ("s:3Kit4HostV6nestedSiyF3PadL_V", outer.key),
                ("s:3Kit4HostV6nestedSiyF5innerL_SiyFSiycfU_3PadL_V", inner.key)
            ]
        ),
        NamedLocals(
            testDescription: "a nested function with no USR",
            functions: [outer, (inner.key, nil)],
            syntax: [outer.key, inner.key],
            rows: [
                ("s:3Kit4HostV6nestedSiyF3PadL_V", nil), ("s:3Kit4HostV6nestedSiyF5innerL_SiyF3PadL_V", nil)
            ]
        ),
        NamedLocals(
            testDescription: "two in one function, and one in another",
            functions: [first, outer],
            syntax: [first.key, outer.key],
            rows: [
                ("s:3Kit4HostV5firstSiyF3PadL0_V", nil), ("s:3Kit4HostV5firstSiyF3PadL_V", nil),
                ("s:3Kit4HostV6nestedSiyF3PadL_V", outer.key)
            ]
        ),
        NamedLocals(
            testDescription: "a function with an Objective-C USR",
            functions: [first, ("Kit::Objc::func go()", "c:@M@Kit@objc(cs)Objc(im)go")],
            syntax: [first.key, "Kit::Objc::func go()"],
            rows: [("s:3Kit4HostV5firstSiyF3PadL_V", first.key), ("s:3Kit4ObjcC2goyyF3PadL_V", nil)]
        ),
        NamedLocals(
            testDescription: "an initial value, which is no record",
            functions: [first],
            syntax: [first.key, "Kit::<context> Kit::Host::static let one: Int = <initializer>"],
            rows: [
                ("s:3Kit4HostV5firstSiyF3PadL_V", first.key), ("s:3Kit4HostV3oneSivpZfiSiyXEfU_3PadL_V", nil)
            ]
        ),
        NamedLocals(
            testDescription: "a function with no Pad on the syntax side",
            functions: [first, outer],
            syntax: [outer.key],
            rows: [("s:3Kit4HostV5firstSiyF3PadL_V", nil), ("s:3Kit4HostV6nestedSiyF3PadL_V", outer.key)]
        )
    ]

    /// The `index` block's facts of the function `key`, whose USRs are
    /// `usr` and `accessor`.
    private static func usrs(_ key: String, _ usr: String?, accessor: String? = nil) -> IndexRecordUSR {
        IndexRecordUSR(key: key, usr: usr, usrAccessor: accessor, reason: nil, coupling: nil)
    }

    /// `Kit`'s type `Pad` in each of `functions`.
    private static func pads(_ functions: [String]) -> [CrossCheckFacts.SyntaxType] {
        functions.map { CrossCheckSamples.syntaxType(CrossCheckSamples.local("Kit", "Pad", in: $0)) }
    }

    /// The `typeIndex` row of a type `Pad` of `Kit` under `usr`.
    private static func pad(_ usr: String) -> IndexTypeRow {
        CrossCheckSamples.indexType(CrossCheckSamples.nominal("Kit", "Pad"), usr: usr, cycle: nil)
    }

    /// M7's row from the type `source` to the type `target`, a plain mention.
    static func plainEdge(_ source: CrossCheckKey, _ target: CrossCheckKey) -> CrossCheckFacts.TypeEdge {
        CrossCheckFacts.TypeEdge(
            target: target,
            source: source,
            container: nil,
            mask: CrossCheckSamples.plainMention,
            file: "Host.swift",
            line: 1,
            column: 1
        )
    }

    @Test(
        "a local type's USR names its function when it begins with the function's, one type to a function",
        arguments: namedLocals
    )
    func namedLocalTypes(_ sample: NamedLocals) {
        let types = CrossCheckFacts.LocalTypes(
            Self.pads(sample.syntax),
            indexTypes: sample.rows.map { Self.pad($0.usr) },
            records: sample.functions.map { Self.usrs($0.key, $0.usr) }
        )

        for row in sample.rows {
            #expect(types.byUSR[SpelledName(row.usr)]?.localTo == row.function, "\(row.usr)")
        }
        #expect(types.identities == Set(types.byUSR.values))
    }

    @Test("a type in a subscript without a written getter begins with the getter's USR, not the subscript's")
    func localTypeOfSubscript() {
        let key = "Kit::Host::subscript(_: Int) -> Int"
        let types = CrossCheckFacts.LocalTypes(
            Self.pads([key]),
            indexTypes: [Self.pad("s:3Kit4HostVyS2icig3PadL_V")],
            records: [Self.usrs(key, "s:3Kit4HostVyS2icip", accessor: "s:3Kit4HostVyS2icig")]
        )

        #expect(types.byUSR.values.map(\.localTo) == [key])
    }

    /// The compiler takes no private type in a function, and SwiftCodeMetrics
    /// gives one nested in a local type no file, so no scan gives this.
    @Test("a file-scoped local type is told apart with its file")
    func fileScopedLocalType() {
        let usr = "s:3Kit4HostV5firstSiyF3PadL_V"
        let pad = SyntaxTypeIdentity(
            module: "Kit",
            typePath: "Pad",
            typeFile: "Host.swift",
            kindClass: .nominal,
            localTo: Self.first.key
        )
        let types = CrossCheckFacts.LocalTypes(
            [CrossCheckSamples.syntaxType(pad)],
            indexTypes: [CrossCheckSamples.indexType(pad, usr: usr, cycle: nil)],
            records: [Self.usrs(Self.first.key, Self.first.usr)]
        )

        #expect(types.byUSR == [SpelledName(usr): pad])
    }

    /// A type can't name a local type of another type's method, so this edge is
    /// made by hand. A scan gives the clause's shape where a local type's method
    /// holds the other local type: `func run() { struct Pad {}; struct Room {
    /// func deep() { struct Leaf { let pad: Pad } } } }`.
    @Test("rule 13: a local type's edge to another function's local type, told apart, is its owner's too")
    func placementToNamedLocal() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let leaf = CrossCheckSamples.local("Core", "Leaf", in: "Core.Host.make()")
        let pad = CrossCheckSamples.local("Core", "Pad", in: "Core.Ledger.make()")
        var facts = Self.ownedFacts(leaf, file: "Host.swift", line: 3, owner: host)
        facts.addBoth(pad)
        facts.functionTypes[leaf.localTo] = Self.function("Host", typeFile: nil, parentKey: nil)
        facts.functionTypes[pad.localTo] = Self.function("Ledger", typeFile: nil, parentKey: nil)
        facts.tellApart([SpelledName("s:Core.Pad"): pad])
        facts.syntaxEdges = [CrossCheckSamples.edge(leaf, pad)]
        var target = CrossCheckSamples.key(pad)
        target.localTo = pad.localTo
        facts.typeEdges = [Self.plainEdge(CrossCheckSamples.key(host), target)]

        #expect(Self.edgeKinds(facts) == ["index Host localTypePlacement", "syntax Leaf localTypePlacement"])
        #expect(Self.matchesReference(facts))
    }

    @Test("two local types of one name in two functions are two: each has its own edges, and none is identityShared")
    func namedLocalsCompared() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let functions = ["Core.Host.make()", "Core.Host.other()"]
        let pads = functions.map { CrossCheckSamples.local("Core", "Collector", in: $0) }
        let usrs = ["s:make9CollectorL_V", "s:other9CollectorL_V"]
        var facts = Self.localFacts(CrossCheckSamples.plainMention)
        facts.addSyntax(pads[1])
        facts.functionTypes[functions[1]] = facts.functionTypes[functions[0]]
        facts.indexTypes.removeAll { $0.typePath == "Collector" }
        facts.indexTypes += usrs.map { CrossCheckSamples.indexType(pads[0], usr: $0, cycle: nil) }
        facts.syntaxEdges = [CrossCheckSamples.edge(pads[1], ledger)]
        let shared = Self.listings(facts, in: .edges)
        facts.localTypes = CrossCheckFacts.LocalTypes(
            facts.syntaxTypes,
            indexTypes: facts.indexTypes,
            records: [Self.usrs(functions[0], "s:make"), Self.usrs(functions[1], "s:other")]
        )
        let block = CrossCheck.make(facts)
        let sources = block.items.compactMap { item in
            if case .syntaxEdge(let edge) = item.detail { edge.source } else { nil }
        }

        #expect(shared == [
            Self.edgeListing("syntax", .identityShared, pads[1], ledger),
            Self.edgeListing("index", .localTypePlacement, host, ledger)
        ])
        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("index", .localTypePlacement, host, ledger),
            Self.edgeListing("syntax", .localTypePlacement, pads[1], ledger)
        ])
        #expect(sources.map(\.localTo) == [functions[1]] && sources.map(\.sharedBy) == [nil])
        #expect(CrossCheckPBT.checkReference(CrossCheckReference.items(of: CrossCheckFactsGen.reference(facts)), block))
    }
}
