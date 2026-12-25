//
//  LawSynthesisTests.swift
//  SwiftStatsCoreTests
//
//  Which conformances with no witness in sight are still hand-written (PRD
//  §7.11): those that wouldn't compile with nothing written, so the witness
//  is somewhere law detection doesn't look. What compiles was asked of
//  swiftc 6.4.4, one type and one conformance at a time.
//

@testable import SwiftStatsCore
import Testing

/// What Swift can't synthesise is custom.
@Suite("Law witnesses Swift can't synthesise")
struct LawSynthesisTests {
    /// A type, and which conformances Swift gives it without a witness.
    struct Sample: CustomTestStringConvertible {
        /// Its declaration, up to the body.
        let head: String
        /// Its members.
        let body: String
        /// The protocols it can conform to in its own file with nothing written.
        let ownFile: Set<String>
        /// Those it can conform to in another file.
        let otherFile: Set<String>

        /// The declaration without its members.
        var testDescription: String { "\(head) { \(body) }" }
    }

    /// The protocols Swift can give a type a witness for.
    private static let protocols = ["Equatable", "Hashable", "Comparable", "Codable", "CaseIterable"]

    /// One type of each kind the rules tell apart.
    static let samples = [
        Sample(
            head: "struct Unit",
            body: "var size: Int",
            ownFile: ["Equatable", "Hashable", "Codable"],
            otherFile: []
        ),
        Sample(
            head: "enum Unit",
            body: "case one, two",
            ownFile: ["Equatable", "Hashable", "Comparable", "Codable", "CaseIterable"],
            otherFile: ["Equatable", "Hashable"]
        ),
        Sample(
            head: "enum Unit",
            body: "case one(Int), two",
            ownFile: ["Equatable", "Hashable", "Comparable", "Codable"],
            otherFile: []
        ),
        Sample(
            head: "enum Unit: String",
            body: "case one, two",
            ownFile: ["Equatable", "Hashable", "Codable", "CaseIterable"],
            otherFile: ["Equatable", "Hashable", "Codable"]
        ),
        Sample(head: "final class Unit", body: "", ownFile: ["Codable"], otherFile: []),
        Sample(head: "actor Unit", body: "", ownFile: [], otherFile: [])
    ]

    /// The implementation of each pair of `Core`'s types with the files
    /// `sources`, each a path under `Sources` and its text, by type and protocol.
    private static func implementations(_ sources: [(path: String, text: String)]) -> [String: String] {
        let modules: Set<String> = ["Core", "Extras", "App"]
        let facts = sources.map { source in
            LawHarness.facts(
                source.text,
                file: "Sources/" + source.path,
                module: String(source.path.prefix { $0 != "/" }),
                isTest: false,
                modules: modules
            )
        }
        let checks = LawCheckCollector.detect(facts, generatedFiles: []).checks
        return Dictionary(uniqueKeysWithValues: checks.map { check in
            ("\(check.type.dropFirst("Core::".count)) \(check.protocolName)", check.implementation.rawValue)
        })
    }

    @Test(
        "a conformance in another file than its type's is custom unless it compiles with nothing written there",
        arguments: samples, protocols
    )
    func otherFile(sample: Sample, protocolName: String) {
        let implementations = Self.implementations([
            ("Core/Unit.swift", "\(sample.head) { \(sample.body) }\n"),
            ("Core/Conformance.swift", "extension Unit: \(protocolName) {}\n")
        ])
        let expected = sample.otherFile.contains(protocolName) ? "synthesized" : "custom"

        #expect(implementations["Unit \(protocolName)"] == expected)
    }

    // CaseIterable and an actor's Codable don't always compile in the type's
    // own file either, but a witness for them is nearly always in sight.
    @Test(
        "a conformance in its type's file is custom when Swift never synthesises it for such a type",
        arguments: samples, ["Equatable", "Hashable", "Comparable"]
    )
    func ownFile(sample: Sample, protocolName: String) {
        let implementations = Self.implementations([
            ("Core/Unit.swift", "\(sample.head) { \(sample.body) }\nextension Unit: \(protocolName) {}\n")
        ])
        let expected = sample.ownFile.contains(protocolName) ? "synthesized" : "custom"

        #expect(implementations["Unit \(protocolName)"] == expected)
    }

    @Test(
        "a type that names RawRepresentable or OptionSet gets all but < from the standard library in any file",
        arguments: ["RawRepresentable", "OptionSet"]
    )
    func rawRepresentable(parent: String) {
        let implementations = Self.implementations([
            ("Core/Unit.swift", "struct Unit: \(parent) { let rawValue: Int }\n"),
            ("Core/Conformance.swift", "extension Unit: Hashable, Equatable, Comparable, Codable {}\n")
        ])

        #expect(implementations["Unit Equatable"] == "synthesized")
        #expect(implementations["Unit Hashable"] == "synthesized")
        #expect(implementations["Unit Codable"] == "synthesized")
        #expect(implementations["Unit Comparable"] == "custom")
    }

    @Test("so does a type whose raw value comes through a protocol, a C type or a typealias", arguments: [
        ("protocol Tagged: RawRepresentable {}", "struct Unit: Tagged { let rawValue: String }"),
        ("protocol Flags: OptionSet {}\nprotocol Marks: Flags {}", "struct Unit: Marks { let rawValue: Int }"),
        ("", "enum Unit: CInt { case one }"),
        ("typealias Code = Int\ntypealias Mark = Code", "enum Unit: Mark { case one }")
    ])
    func rawRepresentableByName(names: String, type: String) {
        let implementations = Self.implementations([
            ("Core/Names.swift", names + "\n"),
            ("Core/Unit.swift", type + "\n"),
            ("Core/Conformance.swift", "extension Unit: Hashable, Comparable, Codable {}\n")
        ])

        #expect(implementations["Unit Hashable"] == "synthesized")
        #expect(implementations["Unit Codable"] == "synthesized")
        #expect(implementations["Unit Comparable"] == "custom")
    }

    @Test("a Codable whose halves are in two files is custom when Swift can't synthesise one there", arguments: [
        ("Encodable", "Decodable"), ("Decodable", "Encodable")
    ])
    func splitCodable(own: String, other: String) {
        let implementations = Self.implementations([
            ("Core/Size.swift", "struct Size: \(own) { var width: Int }\n"),
            ("Core/Whole.swift", "struct Whole: \(own) { var width: Int }\nextension Whole: \(other) {}\n"),
            ("Core/Unit.swift", "enum Unit: String, \(own) { case one }\n"),
            ("Core/Conformance.swift", "extension Size: \(other) {}\nextension Unit: \(other) {}\n")
        ])

        #expect(implementations["Size Codable"] == "custom")
        #expect(implementations["Whole Codable"] == "synthesized")
        #expect(implementations["Unit Codable"] == "synthesized")
    }

    @Test("associated values inside #if keep an enum from being Equatable in another file")
    func conditionalAssociatedValues() {
        let implementations = Self.implementations([
            ("Core/Unit.swift", "enum Unit {\n    case one\n    #if DEBUG\n    case two(Int)\n    #endif\n}\n"),
            ("Core/Conformance.swift", "extension Unit: Equatable {}\n")
        ])

        #expect(implementations["Unit Equatable"] == "custom")
    }

    @Test("an == in the type's module, or in a third one, makes a conformance declared in another module custom")
    func otherModules() {
        let implementations = Self.implementations([
            ("Core/Types.swift", """
                public struct Money { public var cents: Int }
                public func == (lhs: Money, rhs: Money) -> Bool { false }
                public struct Euro { public var cents: Int }
                public struct Price { public var cents: Int }
                public func < (lhs: Price, rhs: Price) -> Bool { false }
                """),
            ("Extras/Euro.swift", "import Core\npublic func == (lhs: Euro, rhs: Euro) -> Bool { false }\n"),
            ("App/App.swift", """
                import Core
                import Extras
                extension Money: Equatable {}
                extension Euro: Equatable {}
                extension Price: Comparable {}
                """)
        ])

        #expect(implementations == [
            "Money Equatable": "custom", "Euro Equatable": "custom", "Price Comparable": "custom"
        ])
    }

    /// A plain enum is `Equatable` where it is declared, so its own
    /// module's `==` is the witness and a third module's isn't.
    @Test("an enum restated as Equatable in another module is custom when its own module writes the ==")
    func restatedEnum() {
        let implementations = Self.implementations([
            ("Core/Types.swift", """
                public enum Coin { case heads, tails }
                public func == (lhs: Coin, rhs: Coin) -> Bool { false }
                public enum Suit { case hearts, spades }
                """),
            ("Extras/Suit.swift", "import Core\npublic func == (lhs: Suit, rhs: Suit) -> Bool { false }\n"),
            ("App/App.swift", """
                import Core
                import Extras
                extension Coin: Equatable {}
                extension Suit: Equatable {}
                """)
        ])

        #expect(implementations == ["Coin Equatable": "custom", "Suit Equatable": "synthesized"])
    }

    @Test("a < from the package's protocol extension makes a struct's Comparable custom in its own file")
    func protocolExtension() {
        let implementations = Self.implementations([
            ("Core/Local.swift", """
                protocol ByID { var id: Int { get } }
                extension ByID { static func < (lhs: Self, rhs: Self) -> Bool { lhs.id < rhs.id } }
                struct Local: ByID, Comparable { var id: Int }
                """)
        ])

        #expect(implementations == ["Local Comparable": "custom"])
    }
}
