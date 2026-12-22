//
//  IndexOrderTests+CodePoint.swift
//  SwiftStatsCoreTests
//
//  The index's orders that decide a result compare texts in code point
//  order (M7 design §4, `CodePointOrder`): the USR join's first getter of
//  a subscript, the newer of two units, the order records are read in,
//  and type ownership's definition order, whose
//  guards tell texts apart by their scalars as the order does (a Hangul
//  syllable and final jamo, `"\u{AC00}\u{11A8}"`, is `==` to `"\u{AC01}"`).
//  Each example takes a pair `String <` puts the other way round (Hangul
//  jamo against a syllable) and a pair NFC bytes put the other way round
//  (`"e\u{301}z"` before `"\u{E9}"`), each listed both ways round.
//

@testable import SwiftStatsCore
import Testing

/// The index's orders that decide a result, in code point order.
extension IndexOrderTests {
    /// Pairs in code point order, the first `String <` gets wrong, the
    /// second NFC bytes.
    static var codePointListings: [M4OrderTests.Listing] {
        [
            M4OrderTests.Listing(first: "\u{1100}\u{1161}", second: "\u{AC00}zf"),
            M4OrderTests.Listing(first: "e\u{301}z", second: "\u{E9}")
        ]
    }

    /// A Hangul syllable and final jamo, which Foundation's NFC leaves apart.
    static let decomposed = "\u{AC00}\u{11A8}"
    /// `decomposed`'s NFC, `==` to it.
    static let composed = "\u{AC01}"
    /// A text code point order puts between `decomposed` and `composed`.
    static let between = "\u{AC00}\u{11A9}"
    /// The three, in code point order.
    static let inCodePointOrder = [decomposed, between, composed].map { Array($0.unicodeScalars) }

    /// An explicit definition of the type `usr`, of index kind `kind`, at
    /// line 1, column 1.
    private static func type(_ usr: String, kind: Int) -> IndexOccurrenceFact {
        USRJoinRuleTests.definition(
            usr,
            at: (line: 1, column: 1),
            kind: kind,
            subkind: IndexSymbolKind.Subkind.plain,
            relations: []
        )
    }

    /// Every ordering of `items`.
    private static func permutations<Item>(_ items: [Item]) -> [[Item]] {
        guard let head = items.first else {
            return [[]]
        }
        return permutations(Array(items.dropFirst())).flatMap { rest in
            (0...rest.count).map { index in
                var ordering = rest
                ordering.insert(head, at: index)
                return ordering
            }
        }
    }

    @Test("""
        of two getters at one place naming the subscript, the one whose USR comes first in code point order is its \
        secondary USR
        """)
    func firstGetter() {
        let accessorOf = IndexSymbolKind.RelationRole.accessorOf
        let names = [USRJoinRuleTests.relation(accessorOf, to: USRJoinRuleTests.subscriptUSR)]
        for listing in Self.codePointListings {
            for listed in listing.listed {
                let getters = listed.map { text in
                    USRJoinRuleTests.accessor(
                        "s:" + text,
                        subkind: IndexSymbolKind.Subkind.accessorGetter,
                        column: 40,
                        relations: names
                    )
                }

                let join = USRJoin(
                    snapshot: USRJoinRuleTests.snapshot([USRJoinRuleTests.subscriptDefinition] + getters),
                    records: [USRJoinRuleTests.subscriptRecord(through: 4)],
                    files: [USRJoinRuleTests.file],
                    changedFiles: []
                )

                let secondary = join.secondary[USRJoinRuleTests.subscriptKey] ?? ""
                #expect(Self.bytes([secondary.text]) == Self.bytes(["s:" + listing.first]))
                #expect(Self.bytes(join.withoutRecord.map { $0.usr ?? "" }) == Self.bytes(["s:" + listing.second]))
            }
        }
    }

    @Test("of two units of one module, file and triple modified at once, the larger name in code point order is kept")
    func newestUnit() throws {
        let harness = try IndexWalkHarness.stale()
        defer { harness.remove() }
        let ring = try harness.unit("Ring.o-2RAFKBSY9VGN2")
        let newer = IndexUnitFact.ModificationDate(seconds: ring.modified.seconds + 1, nanoseconds: 0)
        for listing in Self.codePointListings {
            for listed in listing.listed {
                let units = listed.map { ring.named("Ring.o-" + $0).modifiedAt(newer) }

                let classed = try harness.filter.classify(harness.units + units)

                let kept = classed.filter { $0.unit.name.hasPrefix("Ring.o-") && $0.unitClass == .kept }
                #expect(Self.bytes(kept.map(\.unit.name)) == Self.bytes(["Ring.o-" + listing.second]))
            }
        }
    }

    @Test("the walk reads records by name in code point order, whichever its units name first")
    func recordOrder() throws {
        let harness = try IndexWalkHarness.stale()
        defer { harness.remove() }
        let ring = try harness.unit("Ring.o-2RAFKBSY9VGN2")
        let file = try #require(harness.records.first { ring.records.contains($0.name) }?.file)
        for listing in Self.codePointListings {
            for listed in listing.listed {
                let names = listed.map { "Ring.swift-" + $0 }
                let variant = ring.named("Ring.o-ORDER").forTriple("x86_64-apple-macos14.0").writing(names)
                let source = RecordedIndexSource(
                    units: harness.units + [variant],
                    records: harness.records + names.map { IndexRecordFact(name: $0, file: file, occurrences: []) }
                )

                let snapshot = try IndexWalk.walk(source, filter: harness.filter)

                let read = snapshot.records.map(\.name).filter { name in
                    names.contains { $0.utf8.elementsEqual(name.utf8) }
                }
                let expected = ["Ring.swift-" + listing.first, "Ring.swift-" + listing.second]
                #expect(Self.bytes(read) == Self.bytes(expected))
            }
        }
    }

    @Test("""
        type definitions at one place whose USRs are a Hangul syllable and final jamo, its NFC and a text between \
        them are unplaced in code point order of their USRs, whatever order the index gives them in
        """)
    func definitionUSRs() {
        let file = "Sources/Lib/Types.swift"
        // `==` USRs differ in kind, the composed one's first, so a guard
        // with `!=` would order them by kind against their scalars.
        let definitions = [
            Self.type(Self.decomposed, kind: IndexSymbolKind.struct),
            Self.type(Self.composed, kind: IndexSymbolKind.enum),
            Self.type(Self.between, kind: IndexSymbolKind.class)
        ]
        #expect(IndexSymbolKind.enum < IndexSymbolKind.struct)
        for ordering in Self.permutations(definitions) {
            let ownership = TypeOwnership(
                facts: OccurrenceFacts(occurrences: [file: ordering], targets: [file: "Lib"], joinable: [file]),
                records: [],
                fileScopedTypes: [:],
                testModules: [],
                joinable: [file]
            )

            #expect(ownership.unplaced.map { Array($0.occurrence.usr.text.unicodeScalars) } == Self.inCodePointOrder)
        }
    }

    @Test("""
        type definitions in files named a Hangul syllable and final jamo, its NFC and a text between them sort in \
        code point order of their files, whatever order they come in
        """)
    func definitionFiles() {
        // `==` files differ in line, the composed one's first.
        let located = [
            OccurrenceFacts.Located(
                file: Self.decomposed,
                occurrence: USRJoinRuleTests.method("s:a", at: (line: 5, column: 1))
            ),
            OccurrenceFacts.Located(
                file: Self.composed,
                occurrence: USRJoinRuleTests.method("s:a", at: (line: 1, column: 1))
            ),
            OccurrenceFacts.Located(
                file: Self.between,
                occurrence: USRJoinRuleTests.method("s:a", at: (line: 3, column: 1))
            )
        ]
        for ordering in Self.permutations(located) {
            let sorted = ordering.sorted(by: TypeOwnership.definitionOrder)

            #expect(sorted.map { Array($0.file.unicodeScalars) } == Self.inCodePointOrder)
        }
    }
}
