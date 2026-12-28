//
//  CrossCheckTests+FarFamilies.swift
//  SwiftStatsCoreTests
//
//  The nesting family of a local type inside other local types (M7b, design
//  §6.3 row 12, erratum E17): that of every type around it, as
//  SwiftCodeMetrics' is the outermost one's.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckTests {
    /// A source where `Leaf`'s method names a type that isn't its owner: the
    /// type `Leaf` is in the family of all the same.
    struct FarFamily: Sendable, CustomTestStringConvertible {
        /// How `Leaf` is nested.
        let testDescription: String
        /// The type named.
        let named: String
        /// The source around `Leaf`.
        let source: String
    }

    /// Every nesting tried.
    static let farFamilies = [
        FarFamily(
            testDescription: "two methods out",
            named: "Host",
            source: "struct Host { func a() { struct Outer { func b() { \(leaf("Host")) } } } }"
        ),
        FarFamily(
            testDescription: "two methods out, a type nested in that one",
            named: "Host.Side",
            source: "struct Host { struct Side {}; func a() { struct Outer { func b() { \(leaf("Host.Side")) } } } }"
        ),
        FarFamily(
            testDescription: "three methods out",
            named: "Host",
            source: """
                struct Host { func a() { struct Outer { func b() { struct Middle { func c() {
                    \(leaf("Host"))
                } } } } } }
                """
        ),
        FarFamily(
            testDescription: "a local type two methods out, in a free function",
            named: "Outer",
            source: "func a() { struct Outer { func b() { struct Middle { func c() { \(leaf("Outer")) } } } } }"
        ),
        FarFamily(
            testDescription: "through a local type's stored property",
            named: "Host",
            source: """
                struct Host { func a() { struct Outer { let value: Int = { struct Middle { func c() {
                    \(leaf("Host"))
                } }; return 1 }() } } }
                """
        ),
        FarFamily(
            testDescription: "a local type of another method",
            named: "Near",
            source: """
                struct Host { func a() {
                    struct Near {}
                    struct Outer { func b() { \(leaf("Near")) } }
                } }
                """
        )
    ]

    /// `Leaf`'s declaration, naming `type`.
    private static func leaf(_ type: String) -> String {
        "struct Leaf { func use(_ it: \(type)) {} }"
    }

    @Test("nestingFamily: a local type and a type beyond its owner, at any depth", arguments: farFamilies)
    func farFamily(_ example: FarFamily) throws {
        var facts = try Self.sourceFacts("struct Alpha {}\n\(example.source)", owner: "Leaf")
        let from = try #require(facts.syntaxTypes.first { $0.identity.typePath == "Leaf" }).identity
        let into = try #require(facts.syntaxTypes.first { $0.identity.typePath == example.named }).identity
        facts.typeEdges = [CrossCheckSamples.row(from, into, mask: CrossCheckSamples.plainMention)]

        #expect(facts.syntaxEdges.isEmpty)
        #expect(Self.edgeKinds(facts) == ["index Leaf nestingFamily"])
        #expect(Self.matchesReference(facts))
    }

    /// Two functions each declare an `Outer`, and neither has a USR to tell
    /// them apart, so nothing says which of them the owner is.
    @Test("a type that two syntax types could be leads to no family beyond it")
    func sharedOwnerLeadsNoFurther() throws {
        let source = """
            struct Host { static let value: Int = { struct Outer { func b() { \(Self.leaf("Host")) } }; return 1 }() }
            struct Side { static let value: Int = { struct Outer {}; return 1 }() }
            struct Alpha {}
            """
        var facts = try Self.sourceFacts(source, owner: "Leaf")
        let from = try #require(facts.syntaxTypes.first { $0.identity.typePath == "Leaf" }).identity
        facts.typeEdges = ["Host", "Side"].map { name in
            CrossCheckSamples.row(from, CrossCheckSamples.nominal("Lib", name), mask: CrossCheckSamples.plainMention)
        }

        #expect(Self.edgeKinds(facts) == ["index Leaf unclassified", "index Leaf unclassified"])
        #expect(Self.matchesReference(facts))
    }
}
