import Foundation
@testable import SwiftStatsCore
import Testing

/// The `typeEdge` mask's bits, a pair's OR-ed evidence and the rows'
/// order, on hand-built values (M7b, design §5.1, §5.2, §5.4).
@Suite("Type-edge evidence")
struct TypeEdgeEvidenceTests {
    /// A row to `typePath` (USR `usr`) from the container `container`.
    private static func row(to typePath: String, usr: String, from container: String) -> TypeEdges.Row {
        TypeEdges.Row(
            toUsr: usr,
            toType: TypeIdentity(module: "M", typePath: typePath, typeFile: ""),
            from: .container(container),
            mask: .sameTarget,
            file: "a.swift",
            line: 1,
            column: 1
        )
    }

    @Test("the bits are §5.2's, numbered and named in bit order; bits 6, 7 and 18 onwards are reserved")
    func bits() {
        let numbers = TypeEdgeMask.named.map(\.bit.rawValue.trailingZeroBitCount)
        #expect(numbers == [0, 1, 2, 3, 4, 5, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17])
        #expect(TypeEdgeMask.named.allSatisfy { $0.bit.rawValue.nonzeroBitCount == 1 })
        #expect(TypeEdgeMask.named.map(\.name) == [
            "edge", "sameTarget", "otherTarget", "ownerTarget", "foreignTarget", "nested", "implicit",
            "typeMention", "siteQualifier", "siteSignature", "siteExtensionHead", "sitePlain", "memberCase", "member",
            "siteAttributeName", "siteForeignPlain"
        ])
        #expect(TypeEdgeMask.defined.rawValue == 0b11_1111_1111_0011_1111)
        #expect(TypeEdgeMask([.member, .edge, .sitePlain]).names == ["edge", "sitePlain", "member"])
        #expect(TypeEdgeMask.sites.names == [
            "siteQualifier", "siteSignature", "siteExtensionHead", "sitePlain", "siteAttributeName",
            "siteForeignPlain"
        ])
        for reserved in [1 << 6, 1 << 7, 1 << 18, 1 << 20, -1] {
            #expect(TypeEdgeMask(rawValue: reserved).hasReservedBits)
        }
        #expect(TypeEdgeMask.defined.hasReservedBits == false)
        #expect(TypeEdgeMask().names.isEmpty)
    }

    @Test("each site class has its own site bit, and a plain mention another one abroad")
    func siteBits() {
        let bits = ReferenceSite.allCases.map { $0.bit(isForeign: false) }
        let foreign = ReferenceSite.allCases.map { $0.bit(isForeign: true) }
        #expect(bits == [.siteAttributeName, .siteExtensionHead, .sitePlain, .siteQualifier, .siteSignature])
        #expect(foreign == [.siteAttributeName, .siteExtensionHead, .siteForeignPlain, .siteQualifier, .siteSignature])
        #expect(TypeEdgeMask(bits + foreign) == TypeEdgeMask.sites)
    }

    @Test("""
        a pair's evidence ORs every reference's bits and keeps the first reference by file in code point \
        order, then line, then column, whatever order the references come in
        """)
    func evidence() {
        var evidence = TypeEdgeEvidence(mask: .sameTarget, file: "b.swift", line: 9, column: 1)
        evidence.add(TypeEdgeEvidence(mask: .typeMention, file: "b.swift", line: 9, column: 3))
        #expect(evidence.mask == [.sameTarget, .typeMention] && evidence.column == 1)
        evidence.add(TypeEdgeEvidence(mask: .member, file: "b.swift", line: 2, column: 40))
        #expect((evidence.file, evidence.line, evidence.column) == ("b.swift", 2, 40))
        evidence.add(TypeEdgeEvidence(mask: .implicit, file: "c.swift", line: 1, column: 1))
        #expect((evidence.file, evidence.line, evidence.column) == ("b.swift", 2, 40))
        evidence.add(TypeEdgeEvidence(mask: .edge, file: "B.swift", line: 50, column: 50))
        #expect((evidence.file, evidence.line, evidence.column) == ("B.swift", 50, 50))
        // "e" and U+0301 sorts before "é" (U+00E9) by code points, though
        // `String` reads the two as equal.
        evidence.add(TypeEdgeEvidence(mask: .sitePlain, file: "\u{E9}.swift", line: 1, column: 1))
        evidence.add(TypeEdgeEvidence(mask: .nested, file: "e\u{301}.swift", line: 7, column: 7))
        evidence.add(TypeEdgeEvidence(mask: .otherTarget, file: "\u{E9}.swift", line: 1, column: 1))
        #expect(evidence.file.unicodeScalars.elementsEqual("B.swift".unicodeScalars))
        var accented = TypeEdgeEvidence(mask: .sitePlain, file: "\u{E9}.swift", line: 1, column: 1)
        accented.add(TypeEdgeEvidence(mask: .nested, file: "e\u{301}.swift", line: 7, column: 7))
        #expect(accented.file.unicodeScalars.elementsEqual("e\u{301}.swift".unicodeScalars) && accented.line == 7)
        #expect(evidence.mask == [
            .sameTarget, .otherTarget, .typeMention, .member, .implicit, .edge, .sitePlain, .nested
        ])
    }

    @Test("a container referrer is spelled as the first of its spellings in code point order, whichever comes first")
    func containerSpelling() {
        let (composed, decomposed) = (SpelledFacts.echoes.composed, SpelledFacts.echoes.decomposed)
        for spellings in [[composed, decomposed], [decomposed, composed], [decomposed, decomposed]] {
            let given = spellings.enumerated().map { place, spelling in
                TypeEdgeEvidence(mask: .member, file: "a.swift", line: place, column: 1, container: spelling)
            }
            var evidence = given[0]
            evidence.add(given[1])
            #expect(evidence.container?.unicodeScalars.elementsEqual(decomposed.unicodeScalars) == true)
            #expect(evidence.line == 0)
        }
        var owned = TypeEdgeEvidence(mask: .member, file: "a.swift", line: 1, column: 1)
        owned.add(owned)
        #expect(owned.container == nil)
    }

    @Test("""
        rows are ordered by their parts in code point order, so a decomposed type path sorts before its \
        precomposed spelling, and an owner row before a container row of the same type
        """)
    func ordering() {
        // `String` reads the two paths as equal, which would put the
        // precomposed one first by its USR.
        let precomposed = Self.row(to: "Caf\u{E9}", usr: "s:A", from: "file:a.swift")
        let decomposed = Self.row(to: "Cafe\u{301}", usr: "s:B", from: "file:a.swift")
        let container = Self.row(to: "Cafe", usr: "s:C", from: "file:a.swift")
        let owner = TypeEdges.Row(
            toUsr: "s:C",
            toType: container.toType,
            from: .owner(usr: "s:Z", identity: TypeIdentity(module: "Z", typePath: "Z", typeFile: "")),
            mask: .edge,
            file: "z.swift",
            line: 1,
            column: 1
        )
        for rows in [[precomposed, decomposed, container, owner], [owner, container, decomposed, precomposed]] {
            let ordered = TypeEdges.ordered(rows).map(\.orderKey)
            #expect(ordered == [owner, container, decomposed, precomposed].map(\.orderKey))
        }
    }

    @Test("a scan's parsed files by path keep every file, the first of a repeated path winning")
    func parsedByPath() throws {
        let first = try #require(SourceDecoding.parsedFile(Data("let a = 1\n".utf8), path: "A.swift"))
        let second = try #require(SourceDecoding.parsedFile(Data("let b = 2\n".utf8), path: "B.swift"))
        let repeated = try #require(SourceDecoding.parsedFile(Data("let c = 3\n".utf8), path: "A.swift"))
        let byPath = PackageScanner.parsedByPath([("M", first), ("M", second), ("N", repeated)])
        #expect(byPath.keys.sorted() == ["A.swift", "B.swift"])
        #expect(byPath["A.swift"]?.source == "let a = 1\n" && byPath["B.swift"]?.source == "let b = 2\n")
    }
}
