//
//  CrossCheckTests+NamedOwners.swift
//  SwiftStatsCoreTests
//
//  Local types compared by their functions since 2026-12-27 (M7b, design
//  §3.5), where M7 credits code to one: as rule 13's owner (§6.3), on facts
//  read from source with the index row a `scan --index` of the same source
//  gives, and in a cycle.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckTests {
    /// The facts of `source`, every local type in it told apart by its
    /// function, and M7's one edge to `Alpha` from the type `owner`.
    private static func namedFacts(_ source: String, owner: String) throws -> CrossCheckFacts {
        var facts = try Self.sourceFacts(source, owner: owner)
        let locals = facts.syntaxTypes.map(\.identity).filter { $0.localTo.isEmpty == false }
        facts.tellApart(Dictionary(uniqueKeysWithValues: locals.map { local in
            (SpelledName("s:Lib.\(local.typePath)"), local)
        }))
        let credited = CrossCheckSamples.key(CrossCheckSamples.nominal("Lib", owner))
        let target = CrossCheckSamples.key(CrossCheckSamples.nominal("Lib", "Alpha"))
        facts.typeEdges = [
            Self.plainEdge(
                facts.localTypes.key(credited, usr: "s:Lib.\(owner)"),
                facts.localTypes.key(target, usr: "s:Lib.Alpha")
            )
        ]
        return facts
    }

    @Test("rule 13 from source: a local type's method credits its local type to the first, by its function too")
    func namedLocalOwner() throws {
        let source = """
            struct Host { func run() { struct Outer { func deep() { struct Inner { let alpha: Alpha } } } } }
            struct Alpha {}
            """
        let facts = try Self.namedFacts(source, owner: "Outer")

        #expect(facts.typeEdges.map(\.source?.localTo) == ["Lib::Host::func run()"])
        #expect(Self.edgeKinds(facts) == ["index Outer localTypePlacement", "syntax Inner localTypePlacement"])
        #expect(Self.matchesReference(facts))
    }

    @Test("rule 13 from source: the same where the type named is local too, to the function around both")
    func namedLocalMate() throws {
        let source = """
            func run() { struct Alpha {}; struct Outer { func deep() { struct Inner { let alpha: Alpha } } } }
            """
        let facts = try Self.namedFacts(source, owner: "Outer")

        #expect(facts.typeEdges.map(\.target.localTo) == ["Lib::func run()"])
        #expect(Self.edgeKinds(facts) == ["index Outer localTypePlacement", "syntax Inner localTypePlacement"])
        #expect(Self.matchesReference(facts))
    }

    /// In each of two functions the methods of two local types take each
    /// other, and M7 credits a method's code to its local type. So both sides
    /// have both cycles.
    @Test("cycles of local types of one name in two functions are two on both sides, and agree")
    func namedLocalCycles() {
        var facts = CrossCheckSamples.facts()
        var stated: [SpelledName: SyntaxTypeIdentity] = [:]
        for (number, function) in ["first", "second"].enumerated() {
            let pair = ["One", "Two"].map { CrossCheckSamples.local("Core", $0, in: "Core.\(function)()") }
            let usrs = pair.map { "s:\(function).\($0.typePath)" }
            let keys = pair.map { local in
                var key = CrossCheckSamples.key(local)
                key.localTo = local.localTo
                return key
            }
            for (local, usr) in zip(pair, usrs) {
                facts.addSyntax(local)
                facts.indexTypes.append(CrossCheckSamples.indexType(local, usr: usr, cycle: 1 + number))
                stated[SpelledName(usr)] = local
            }
            facts.syntaxEdges += [CrossCheckSamples.edge(pair[0], pair[1]), CrossCheckSamples.edge(pair[1], pair[0])]
            facts.syntaxCycles.append(pair)
            facts.typeEdges += [Self.plainEdge(keys[0], keys[1]), Self.plainEdge(keys[1], keys[0])]
        }
        facts.tellApart(stated)
        let block = CrossCheck.make(facts)

        #expect(block.items.map(CrossCheckListing.init).isEmpty)
        #expect(block.agreements.first { $0.family == .cycles }?.count == 2)
        #expect(Self.matchesReference(facts))
    }

    /// M7 credits the local type in the initial value to `Host`, whose method
    /// the code is in, as a scan of a small package shows. Row 13 says the
    /// owner is "the type M7 credits", but its second step takes the innermost
    /// type record around the local type, which is `Outer`'s. So both edges
    /// are `unclassified`. The sentence and the step disagree, and the owner
    /// hasn't ruled on it.
    @Test("rule 13 from source: a local type in a local type's initial value is credited as M7 does", arguments: [
        "let", "static let"
    ])
    func namedInitialValueOwner(_ keyword: String) throws {
        let source = """
            struct Host { func run() { struct Outer {
                \(keyword) value: Int = { struct Held { let alpha: Alpha }; return 1 }()
            } } }
            struct Alpha {}
            """
        let facts = try Self.sourceFacts(source, owner: "Host")

        withKnownIssue("the owner is the type around the initial value, not the one M7 credits") {
            #expect(Self.edgeKinds(facts) == ["index Host localTypePlacement", "syntax Held localTypePlacement"])
        }
        #expect(Self.matchesReference(facts))
    }
}
