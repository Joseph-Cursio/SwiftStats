//
//  TypeNestingTests+Extensions.swift
//  SwiftStatsCoreTests
//
//  Types declared in an extension that names its type another way than the
//  type's declaration does: by its module, by a typealias, with generic
//  arguments, or without its backticks. The type's path then doesn't
//  continue the extended type's, but the index names the type extended, so
//  the one is nested in the other, and not in a type that merely holds the
//  typealias. A type in a stored property's initial value is nested in
//  none, though the index gives it the property's type as its parent.
//

@testable import SwiftStatsCore
import Testing

/// Nesting read from the index's parents.
extension TypeNestingTests {
    /// An extension of a type that spells it another way, and the type
    /// declared in it.
    struct Respelled: Sendable, CustomTestStringConvertible {
        /// The lines before the extension, the first declaring the type.
        let declaration: String
        /// The extended type as the extension names it.
        let head: String

        /// The extension's head.
        var testDescription: String {
            "extension \(head)"
        }

        /// Where the index files the extended type on the extension's line:
        /// after its module, when the head names one.
        var column: Int {
            let module = ["Lib.", "Lib::"].first(where: head.hasPrefix) ?? ""
            return "extension \(module)".utf8.count + 1
        }

        /// The whole text: the extension is on line 3.
        var source: String {
            "\(declaration)\nextension \(head) { struct Nest { struct Tip {} } }\nstruct Aside {}\n"
        }
    }

    /// The ways to spell the type, and the plain one.
    static let respelled = [
        Respelled(declaration: "struct Host {}\n", head: "Host"),
        Respelled(declaration: "struct Host {}\n", head: "Lib.Host"),
        Respelled(declaration: "struct Host {}\n", head: "Lib::Host"),
        Respelled(declaration: "struct Host {}\ntypealias Alias = Host", head: "Alias"),
        Respelled(declaration: "struct Host<T> {}\n", head: "Host<Int>"),
        Respelled(declaration: "struct `Host` {}\n", head: "Host"),
        Respelled(declaration: "struct Host {}\n", head: "`Host`")
    ]

    /// The types `occurrences` in `file` define, placed on `records`.
    private static func ownership(
        _ occurrences: [IndexOccurrenceFact],
        in file: String,
        records: [TypeRecord]
    ) -> TypeOwnership {
        TypeOwnership(
            facts: OccurrenceFacts(occurrences: [file: occurrences], targets: [file: "Lib"], joinable: [file]),
            records: records,
            fileScopedTypes: [:],
            testModules: [],
            joinable: [file]
        )
    }

    @Test(
        "a type in an extension is nested in the type extended, however the extension spells it, and so are its own",
        arguments: respelled
    )
    func respelledExtension(sample: Respelled) throws {
        let host = "s:3Lib4HostV"
        let nest = "s:3Lib4HostV4NestV"
        let nestColumn = "extension \(sample.head) { struct ".utf8.count + 1
        let structKind = IndexSymbolKind.struct
        let records = CollectorHarness.types(sample.source)
        let file = try #require(records.first?.file)
        let ownership = Self.ownership(
            Self.extension("s:e:" + nest, of: host, at: SourcePosition(line: 3, column: sample.column)) + [
                Self.definition(host, "Host", structKind, at: SourcePosition(line: 1, column: 8)),
                Self.definition(
                    nest,
                    "Nest",
                    structKind,
                    at: SourcePosition(line: 3, column: nestColumn),
                    in: "s:e:" + nest
                ),
                Self.definition(
                    nest + "3TipV",
                    "Tip",
                    structKind,
                    at: SourcePosition(line: 3, column: nestColumn + "Nest { struct ".utf8.count),
                    in: nest
                ),
                Self.definition("s:3Lib5AsideV", "Aside", structKind, at: SourcePosition(line: 4, column: 8))
            ],
            in: file,
            records: records
        )
        let names = SpelledName.init(_:)

        #expect(ownership.types.count == 4 && ownership.unplaced.isEmpty)
        #expect(ownership.isNested(names(nest), names(host)) && ownership.isNested(names(host), names(nest)))
        #expect(ownership.isNested(names(nest + "3TipV"), names(host)))
        #expect(ownership.isNested(names(nest + "3TipV"), names(nest)))
        #expect(ownership.isNested("s:3Lib5AsideV", names(host)) == false)
        #expect(ownership.isNested("s:3Lib5AsideV", names(nest)) == false)
    }

    @Test("a type in an extension of a typealias is nested in the type it stands for, not in the typealias's holder")
    func typealiasHolder() throws {
        let source = """
        struct Host {}
        enum Names { typealias Held = Host }
        extension Names.Held { struct Nest {} }
        """
        let records = CollectorHarness.types(source)
        let file = try #require(records.first?.file)
        let ownership = Self.ownership(
            Self.extension("s:e:Nest", of: "s:Host", at: SourcePosition(line: 3, column: 17)) + [
                Self.definition("s:Host", "Host", IndexSymbolKind.struct, at: SourcePosition(line: 1, column: 8)),
                Self.definition("s:Names", "Names", IndexSymbolKind.enum, at: SourcePosition(line: 2, column: 6)),
                Self.definition(
                    "s:Nest",
                    "Nest",
                    IndexSymbolKind.struct,
                    at: SourcePosition(line: 3, column: 31),
                    in: "s:e:Nest"
                )
            ],
            in: file,
            records: records
        )

        #expect(ownership.types.count == 3 && ownership.unplaced.isEmpty)
        #expect(ownership.isNested("s:Nest", "s:Host"))
        #expect(ownership.isNested("s:Nest", "s:Names") == false)
    }

    @Test("""
        a type in an extension of a type with no type record, such as one a macro wrote, is nested in the package \
        type around that one
        """)
    func unrecordedHolder() throws {
        let source = "struct Host {}\nextension Host.Made { struct Row {} }\n"
        let records = CollectorHarness.types(source)
        let file = try #require(records.first?.file)
        let structKind = IndexSymbolKind.struct
        let ownership = Self.ownership(
            Self.extension("s:e:Row", of: "s:Made", at: SourcePosition(line: 2, column: 16)) + [
                Self.definition("s:Host", "Host", structKind, at: SourcePosition(line: 1, column: 8)),
                Self.definition("s:Made", "Made", structKind, at: SourcePosition(line: 1, column: 1), in: "s:Host"),
                Self.definition("s:Row", "Row", structKind, at: SourcePosition(line: 2, column: 30), in: "s:e:Row")
            ],
            in: file,
            records: records
        )

        #expect(ownership.types.count == 2 && ownership.unplaced.map(\.occurrence.usr) == ["s:Made"])
        #expect(ownership.isNested("s:Row", "s:Host"))
        #expect(ownership.owner(of: "s:e:Row") == nil)
    }

    @Test("""
        a type in a stored property's initial value is nested in no type, though the index gives it the \
        property's; a type nested in it is nested in it alone
        """)
    func typeInInitialValue() throws {
        let source = "struct Host { var made: Int = { struct Made { struct Part {} }; return 1 }() }"
        let records = CollectorHarness.types(source)
        let file = try #require(records.first?.file)
        let structKind = IndexSymbolKind.struct
        let ownership = Self.ownership(
            [
                Self.definition("s:Host", "Host", structKind, at: SourcePosition(line: 1, column: 8)),
                Self.definition("s:Made", "Made", structKind, at: SourcePosition(line: 1, column: 40), in: "s:Host"),
                Self.definition("s:Part", "Part", structKind, at: SourcePosition(line: 1, column: 54), in: "s:Made")
            ],
            in: file,
            records: records
        )

        #expect(ownership.types.count == 3 && ownership.unplaced.isEmpty)
        #expect(ownership.isNested("s:Made", "s:Host") == false)
        #expect(ownership.isNested("s:Part", "s:Made"))
        #expect(ownership.isNested("s:Part", "s:Host") == false)
    }
}
