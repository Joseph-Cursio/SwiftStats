//
//  M4OrderTests.swift
//  SwiftStatsCoreTests
//
//  The M4 orders that number stored rows compare texts in NFC by their
//  bytes (decided 2026-12-08): clone copies and classes, and the tool's
//  merge order, here; law pairs, the site a pair is declared at,
//  ambiguous names and conformances here too; candidates and history in
//  `M4OrderTests+History`. Each example lists both pairs of `NFCPairs`
//  both ways round and compares UTF-8 bytes. A respelled prefix shows an
//  order that followed the listing; the Hangul pair shows `String <`'s
//  wrong way round.
//

import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// The M4 orders behind stored ordinals, in NFC.
@Suite("M4 orders in NFC")
struct M4OrderTests {
    /// One pair of `NFCPairs` and both listings of it.
    struct Listing {
        /// The text first in NFC-byte order.
        let first: String
        /// The text second in NFC-byte order.
        let second: String

        /// The pair in NFC-byte order, then reversed.
        var listed: [[String]] {
            [[first, second], [second, first]]
        }
    }

    /// A source file law detection reads.
    private struct Source {
        /// Its path.
        let file: String
        /// Its module.
        let module: String
        /// Whether a test target compiles it.
        let isTest: Bool
        /// Its text.
        let text: String
    }

    /// Each pair of `NFCPairs`.
    static var listings: [Listing] {
        NFCPairs.pairs.map { Listing(first: $0.first, second: $0.second) }
    }

    /// The UTF-8 bytes of each of `texts`, so two spellings never compare equal.
    static func bytes(_ texts: [String]) -> [[UInt8]] {
        texts.map { Array($0.utf8) }
    }

    /// A copy in `path` on lines 1 to 2, as the tool writes it.
    private static func copy(in path: String) -> CloneDetectorOutput.Instance {
        CloneDetectorOutput.Instance(path: path, startLine: 1, startColumn: 1, endLine: 2, endColumn: 2)
    }

    /// A class of `mass` with a copy in each of `paths`.
    private static func clone(mass: Int, paths: [String]) -> CloneDetectorOutput.Clone {
        CloneDetectorOutput.Clone(
            fingerprint: "",
            mass: mass,
            lineSpan: 2,
            similarity: nil,
            instances: paths.map(copy(in:))
        )
    }

    /// A clone run that ran, its subtree pass reporting `clones`.
    private static func cloneRun(_ clones: [CloneDetectorOutput.Clone]) -> CloneRun {
        IntegerEdgesPBT.cloneRun([
            .subtree: CloneDetectorOutput(tool: "", version: "", duplicatedLines: 0, clones: clones)
        ])
    }

    /// The law checks detection gives for `sources`.
    private static func laws(_ sources: [Source]) -> LawReport {
        let facts = sources.map { source in
            LawHarness.facts(source.text, file: source.file, module: source.module, isTest: source.isTest)
        }
        return LawCheckCollector.detect(facts, generatedFiles: [])
    }

    /// Production `text` of module Core at `file`.
    private static func core(_ file: String, _ text: String) -> Source {
        Source(file: file, module: "Core", isTest: false, text: text)
    }

    @Test("a class's copies are sorted by path in NFC bytes")
    func cloneCopies() throws {
        for listing in Self.listings {
            for paths in listing.listed {
                let mapping = CloneMapper(records: [], parsed: [])
                    .mapping(of: Self.cloneRun([Self.clone(mass: 1, paths: paths)]))
                let copies = try #require(mapping?.report.classes.first?.instances)

                #expect(Self.bytes(copies.map(\.file)) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("classes are numbered by their first copy's path in NFC bytes, before mass")
    func cloneNumbering() throws {
        for listing in Self.listings {
            let clones = [Self.clone(mass: 2, paths: [listing.second]), Self.clone(mass: 1, paths: [listing.first])]
            for reported in [clones, clones.reversed()] {
                let mapping = CloneMapper(records: [], parsed: []).mapping(of: Self.cloneRun(reported))
                let classes = try #require(mapping?.report.classes)
                let firstCopies = classes.compactMap { $0.instances.first?.file }

                #expect(classes.map(\.ordinal) == [1, 2])
                #expect(classes.map(\.mass) == [1, 2])
                #expect(Self.bytes(firstCopies) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("the merge takes classes of one mass and pass by their earliest copy's path in NFC bytes")
    func cloneMerge() {
        for listing in Self.listings {
            for paths in listing.listed {
                let classes = paths.map { path in
                    PassClone(pass: .subtree, clone: Self.clone(mass: 1, paths: [path]))
                }

                let merged = CloneMerge.merged(classes).compactMap { $0.clone.instances.first?.path }

                #expect(Self.bytes(merged) == Self.bytes([listing.first, listing.second]))
                #expect(Self.copy(in: listing.first) < Self.copy(in: listing.second))
                #expect((Self.copy(in: listing.second) < Self.copy(in: listing.first)) == false)
            }
        }
    }

    @Test("law pairs are sorted by type in NFC bytes")
    func lawPairs() {
        for listing in Self.listings {
            for names in listing.listed {
                let report = Self.laws(names.enumerated().map { offset, name in
                    Self.core("Sources/Core/T\(offset).swift", "struct \(name): Equatable { var value: Int }\n")
                })

                let expected = ["Core::" + listing.first, "Core::" + listing.second]
                #expect(Self.bytes(report.checks.map(\.type)) == Self.bytes(expected))
                #expect(report.checks.allSatisfy { $0.protocolName == "Equatable" })
            }
        }
    }

    @Test("a pair is declared at the first site by path in NFC bytes")
    func lawSite() throws {
        for listing in Self.listings {
            for paths in listing.listed {
                let report = Self.laws(
                    [Self.core("Sources/Core/Point.swift", "struct Point { var value: Int }\n")]
                        + paths.map { Self.core($0, "extension Point: Equatable {}\n") }
                )
                let check = try #require(report.checks.first)

                #expect(report.checks.count == 1)
                #expect(Self.bytes([check.file]) == Self.bytes([listing.first]))
            }
        }
    }

    @Test("ambiguous names are sorted in NFC bytes")
    func ambiguousNames() {
        for listing in Self.listings {
            for names in listing.listed {
                let declared = names.map { "struct \($0) {}\n" }.joined()
                let calls = names.map { "func check\($0)() { checkEquatablePropertyLaws(for: \($0).self) }\n" }
                let tests = calls.joined()
                let report = Self.laws([
                    Self.core("Sources/Core/Twins.swift", declared),
                    Source(file: "Sources/Extras/Twins.swift", module: "Extras", isTest: false, text: declared),
                    Source(file: "Tests/CoreTests/TwinTests.swift", module: "CoreTests", isTest: true, text: tests)
                ])

                #expect(Self.bytes(report.ambiguousNames) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("a type's conformances are sorted in NFC bytes")
    func conformances() throws {
        for listing in Self.listings {
            for names in listing.listed {
                let tree = Parser.parse(source: "struct Twin: \(names.joined(separator: ", ")) {}\n")
                let declaration = try #require(tree.statements.first?.item.as(StructDeclSyntax.self))

                let sorted = Conformances.sorted(declaration.inheritanceClause)

                #expect(Self.bytes(sorted) == Self.bytes([listing.first, listing.second]))
            }
        }
    }

    @Test("two protocols whose names differ only in Unicode form are two conformances", arguments:
        SpelledTypeTests.orders)
    func spelledConformances(names: [String]) throws {
        let tree = Parser.parse(source: "struct Twin: \(names[0]), \(names[1]), \(names[0]) {}\n")
        let declaration = try #require(tree.statements.first?.item.as(StructDeclSyntax.self))

        let sorted = Conformances.sorted(declaration.inheritanceClause)

        #expect(Self.bytes(sorted) == Self.bytes([SpelledFacts.decomposed, SpelledFacts.composed]))
    }
}
