//
//  SpelledTypeTests.swift
//  SwiftStatsCoreTests
//
//  Two types of one target whose names differ only in how an accent is
//  encoded are two types to Swift, so what is nested in one isn't nested in
//  the other: their edges, their cycle, a function's references to both,
//  their dead lines and their functions' owners are each type's own
//  (issue 77). Two Objective-C classes, whose USRs are equal to `String`
//  too, are in `SpelledClassTests`.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Two types whose names `String`'s `==` reads as equal.
@Suite("Types whose names differ only in Unicode form")
struct SpelledTypeTests {
    /// The lines of `SpelledTypes`' two structs, 4 and 7, and of the one
    /// function extending the second.
    private static let deadLines = 12
    /// `Écho` in NFC, then in NFD; and the other way round.
    static let orders = [
        [SpelledFacts.composed, SpelledFacts.decomposed], [SpelledFacts.decomposed, SpelledFacts.composed]
    ]

    /// `text` with every scalar that isn't ASCII escaped, to tell two
    /// spellings apart.
    static func escaped(_ text: String) -> String {
        text.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
    }

    /// The identity of `path` in `Lib`.
    private static func identity(_ path: String) -> TypeIdentity {
        TypeIdentity(module: "Lib", typePath: path, typeFile: "")
    }

    @Test("""
        a type is nested in the type its path begins with byte for byte, and is the type spelled so
        """, arguments: orders)
    func identities(names: [String]) {
        let (one, other) = (Self.identity(names[0]), Self.identity(names[1]))
        let deep = Self.identity(names[1] + ".Deep")

        #expect(deep.isNested(in: other))
        #expect(deep.isNested(in: one) == false)
        #expect(one.isSameType(as: one))
        #expect(one.isSameType(as: other) == false)
        #expect(deep.isNested(in: deep) == false)
    }

    @Test("backticks tell no names apart, but the dot between a pair of them is part of the name")
    func escapedNesting() {
        let (loose, pin) = (Self.identity("`Loose`"), Self.identity("Loose.Pin"))
        let version = Self.identity("`v1.0`")
        let accented = Self.identity("`\(SpelledFacts.composed)`")

        #expect(pin.isNested(in: loose) && loose.isNested(in: pin) == false)
        #expect(Self.identity("`Loose`.Pin.`init`").isNested(in: pin))
        #expect(Self.identity("Loose").isNested(in: loose) == false)
        #expect(Self.identity("Looser.Pin").isNested(in: loose) == false)
        #expect(Self.identity("`v1.0`.Part").isNested(in: version))
        #expect(version.isNested(in: Self.identity("v1")) == false)
        #expect(Self.identity("v1.`0`").isNested(in: version) == false)
        #expect(Self.identity(SpelledFacts.composed + ".Deep").isNested(in: accented))
        #expect(Self.identity(SpelledFacts.decomposed + ".Deep").isNested(in: accented) == false)
    }

    @Test("""
        each names the other's type: both edges count, none is nested, and the two make a cycle
        """, arguments: orders)
    func edgesAndCycle(names: [String]) throws {
        let library = try SpelledTypes(first: names[0], second: names[1])
        defer { library.remove() }
        let coupling = try library.coupling
        let edges = coupling.typeEdges.rows.compactMap { row -> String? in
            guard case let .owner(usr, _) = row.from, row.mask.contains(.edge) else {
                return nil
            }
            return usr + " " + row.toUsr
        }

        #expect(Set(edges) == [
            SpelledTypes.first + " " + SpelledTypes.second, SpelledTypes.first + " " + SpelledTypes.deep,
            SpelledTypes.deep + " " + SpelledTypes.first
        ])
        #expect(coupling.typeEdges.rows.contains { $0.mask.contains(.nested) } == false)
        #expect(coupling.typeEdges.siteNotFound == 0)
        let cycles = Dictionary(uniqueKeysWithValues: coupling.types.map { ($0.usr, $0.cycle) })
        #expect(cycles == [SpelledTypes.first: 1, SpelledTypes.deep: 1, SpelledTypes.second: nil])
    }

    @Test("""
        a function naming both has a reference to each, in the coupling and read back from a store
        """, arguments: orders)
    func familyReferences(names: [String]) throws {
        let library = try SpelledTypes(first: names[0], second: names[1])
        defer { library.remove() }
        let references = try library.coupling.familyTypeReferences

        let expected = [SpelledFacts.decomposed, SpelledFacts.composed].map(Self.escaped)
        #expect(references.map { Self.escaped($0.typePath) } == expected)
        #expect(Set(references).count == 2)
        #expect(references[0] != references[1])
        let rows = references.map { FamilyTypeReferenceRow($0, snapshotId: 1).reference }
        #expect(rows == references)
    }

    @Test("""
        both unused: each covers its own functions, the nested type's go with the type it is in, and every line \
        of the two counts, with the index's owners and without
        """, arguments: orders)
    func deadCode(names: [String]) throws {
        let library = try SpelledTypes(first: names[0], second: names[1])
        defer { library.remove() }
        let output = PeripheryOutput(version: "3.28.0", retained: [], entries: [
            try library.unused(SpelledTypes.first, ordinal: 1), try library.unused(SpelledTypes.second, ordinal: 2)
        ])

        for index in [try library.coupling.deadCode, nil] {
            let report = DeadCodeMapper(scan: library.scan, index: index).report(output)
            let named = Dictionary(uniqueKeysWithValues: library.scan.records.map { ($0.key, $0.name) })
            let covered = report.records.map { "\(named[$0.key] ?? $0.key) \($0.declaration)" }
            #expect(Set(covered) == ["one 1", "two 2", "three 2", "four 2"])
            #expect(report.deadLines["production"] == ["Lib": Self.deadLines], "with the index: \(index != nil)")
        }
    }
}
