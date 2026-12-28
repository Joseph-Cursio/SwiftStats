import SwiftParser
@testable import SwiftStatsCore
import Testing

/// Which package types are nested in which (M7, design §4.3), so that
/// their references to each other make no USR type-cycle edge: from source
/// text and hand-made definitions, each with its parent as Swift 6.4.4's
/// index gives it, no fixture or index store. Types in extensions that
/// spell their type another way are in `TypeNestingTests+Extensions`.
@Suite("Type nesting")
struct TypeNestingTests {
    /// The USR of `source`'s private extension.
    private static let helpers = "s:e:s:3Lib5OuterV6Helper"
    /// A type with a `private` nested class, a type declared in a
    /// `private extension`, a file-scoped type with a nested one, and a
    /// type whose name merely starts with another's.
    private static let source = """
        struct Outer {
            func make() -> Int { 1 }
            private final class Visitor {
                let outer = Outer()
            }
        }
        private extension Outer {
            struct Helper {}
        }
        private struct Hidden {
            struct Inside {}
        }
        struct OuterBand {}
        """

    /// `source`'s types.
    private static let types = [
        definition("s:3Lib5OuterV", "Outer", IndexSymbolKind.struct, at: SourcePosition(line: 1, column: 8)),
        definition(
            "s:3Lib5OuterV7Visitor",
            "Visitor",
            IndexSymbolKind.class,
            at: SourcePosition(line: 3, column: 25),
            in: "s:3Lib5OuterV"
        ),
        definition(
            "s:3Lib5OuterV6Helper",
            "Helper",
            IndexSymbolKind.struct,
            at: SourcePosition(line: 8, column: 12),
            in: helpers
        ),
        definition("s:3Lib6HiddenV", "Hidden", IndexSymbolKind.struct, at: SourcePosition(line: 10, column: 16)),
        definition(
            "s:3Lib6HiddenV6Inside",
            "Inside",
            IndexSymbolKind.struct,
            at: SourcePosition(line: 11, column: 12),
            in: "s:3Lib6HiddenV"
        ),
        definition("s:3Lib9OuterBandV", "OuterBand", IndexSymbolKind.struct, at: SourcePosition(line: 13, column: 8))
    ]

    /// An explicit definition of `usr`, of index kind `kind`, named `name`
    /// at `position`, in no other declaration.
    static func definition(
        _ usr: String,
        _ name: String,
        _ kind: Int,
        at position: SourcePosition
    ) -> IndexOccurrenceFact {
        definition(usr, name, kind, at: position, in: nil)
    }

    /// An explicit definition of `usr`, of index kind `kind`, named `name`
    /// at `position`, a child of `parent` when given.
    static func definition(
        _ usr: String,
        _ name: String,
        _ kind: Int,
        at position: SourcePosition,
        in parent: String?
    ) -> IndexOccurrenceFact {
        occurrence(
            (usr, name),
            kind,
            at: position,
            role: IndexSymbolKind.Role.definition,
            relations: parent.map { [relation(IndexSymbolKind.RelationRole.childOf, to: $0)] } ?? []
        )
    }

    /// What the index holds at `position`, where an extension of `type`
    /// names it: the extension `usr`'s definition, and a reference to the
    /// type, which it extends.
    static func `extension`(_ usr: String, of type: String, at position: SourcePosition) -> [IndexOccurrenceFact] {
        [
            definition(usr, usr, IndexSymbolKind.extension, at: position),
            occurrence(
                (type, type),
                IndexSymbolKind.struct,
                at: position,
                role: IndexSymbolKind.Role.reference,
                relations: [relation(IndexSymbolKind.RelationRole.extendedBy, to: usr)]
            )
        ]
    }

    /// An occurrence of `symbol`, of index kind `kind`, at `position`.
    private static func occurrence(
        _ symbol: (usr: String, name: String),
        _ kind: Int,
        at position: SourcePosition,
        role: UInt64,
        relations: [IndexOccurrenceFact.Relation]
    ) -> IndexOccurrenceFact {
        IndexOccurrenceFact(
            line: position.line,
            column: position.column,
            roles: relations.reduce(role) { $0 | $1.roles },
            usr: SpelledName(symbol.usr),
            name: symbol.name,
            kind: kind,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0,
            relations: relations
        )
    }

    /// A relation of role `role` to `usr`.
    private static func relation(_ role: UInt64, to usr: String) -> IndexOccurrenceFact.Relation {
        IndexOccurrenceFact.Relation(
            roles: role,
            usr: SpelledName(usr),
            name: usr,
            kind: IndexSymbolKind.struct,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0
        )
    }

    /// The ownership `source`'s type records, `types` and its extension
    /// give, in a production target.
    private static func ownership() throws -> TypeOwnership {
        let extended = Self.extension(helpers, of: "s:3Lib5OuterV", at: SourcePosition(line: 7, column: 19))
        let records = CollectorHarness.types(source)
        let file = try #require(records.first?.file)
        let facts = OccurrenceFacts(
            occurrences: [file: types + extended],
            targets: [file: "Lib"],
            joinable: [file]
        )
        return TypeOwnership(
            facts: facts,
            records: records,
            fileScopedTypes: [file: FileScopedTypes.paths(in: Parser.parse(source: source))],
            testModules: [],
            joinable: [file]
        )
    }

    @Test("""
        a private type nested in a plain one, or declared in a private extension of it, is nested in it though \
        only the inner type is file-scoped
        """)
    func privateNestedType() throws {
        let ownership = try Self.ownership()
        #expect(ownership.types.count == Self.types.count && ownership.unplaced.isEmpty)
        let outer = try #require(ownership.types["s:3Lib5OuterV"]?.identity)
        let visitor = try #require(ownership.types["s:3Lib5OuterV7Visitor"]?.identity)
        #expect(outer.typeFile.isEmpty && visitor.typePath == "Outer.Visitor" && visitor.typeFile.isEmpty == false)
        #expect(ownership.isNested("s:3Lib5OuterV", "s:3Lib5OuterV7Visitor"))
        #expect(ownership.isNested("s:3Lib5OuterV7Visitor", "s:3Lib5OuterV"))
        #expect(ownership.isNested("s:3Lib5OuterV", "s:3Lib5OuterV6Helper"))
        #expect(ownership.isNested("s:3Lib6HiddenV6Inside", "s:3Lib6HiddenV"))
    }

    @Test("""
        a type inside a macro's closure, which the scan doesn't measure, finds no type record: it is no package \
        type, and the index collector's warning names it with its place, the first five of many
        """)
    func unplacedTypes() throws {
        let macroSource = """
            struct Shown {}
            #Preview {
                struct Demo {}
            }
            """
        let records = CollectorHarness.types(macroSource)
        let file = try #require(records.first?.file)
        let macroDefinitions = [
            Self.definition("s:3Lib5ShownV", "Shown", IndexSymbolKind.struct, at: SourcePosition(line: 1, column: 8)),
            Self.definition("s:3Lib4DemoV", "Demo", IndexSymbolKind.struct, at: SourcePosition(line: 3, column: 12))
        ]
        let ownership = TypeOwnership(
            facts: OccurrenceFacts(occurrences: [file: macroDefinitions], targets: [file: "Lib"], joinable: [file]),
            records: records,
            fileScopedTypes: [:],
            testModules: [],
            joinable: [file]
        )

        #expect(Array(ownership.types.keys) == ["s:3Lib5ShownV"])
        #expect(ownership.unplaced.map(\.occurrence.usr) == ["s:3Lib4DemoV"])
        let warning = try #require(IndexCoupling.unplacedWarning(ownership.unplaced))
        #expect(warning.file == nil)
        #expect(warning.message == "index: 1 package type definitions found no type record of their kind (a type "
            + "the scan doesn't measure, such as one inside a macro's closure), so they have no type row, fan-in or "
            + "cycle: Demo (\(file):3)")
        #expect(IndexCarry.describesResults(warning))
        #expect(IndexCoupling.unplacedWarning([]) == nil)
        let many = Array(repeating: ownership.unplaced[0], count: 7)
        let named = Array(repeating: "Demo (\(file):3)", count: 5).joined(separator: ", ")
        #expect(IndexCoupling.unplacedWarning(many)?.message.hasSuffix(": " + named + "; and 2 more") == true)
        #expect(IndexCoupling.unplacedWarning(Array(many.prefix(5)))?.message.hasSuffix(": " + named) == true)
    }

    @Test("siblings, unrelated types and a type whose name only starts with another's aren't nested")
    func unrelatedTypes() throws {
        let ownership = try Self.ownership()
        #expect(ownership.isNested("s:3Lib5OuterV", "s:3Lib9OuterBandV") == false)
        #expect(ownership.isNested("s:3Lib5OuterV7Visitor", "s:3Lib5OuterV6Helper") == false)
        #expect(ownership.isNested("s:3Lib5OuterV", "s:3Lib6HiddenV") == false)
        #expect(ownership.isNested("s:3Lib5OuterV", "s:3Lib5Other") == false)
    }

    @Test("""
        a type isn't nested in a type of its path in another target, in a file-scoped type of another file, or \
        in itself
        """)
    func identities() {
        let inner = TypeIdentity(module: "Lib", typePath: "Outer.Visitor", typeFile: "Sources/Lib/A.swift")
        #expect(inner.isNested(in: TypeIdentity(module: "Lib", typePath: "Outer", typeFile: "")))
        #expect(inner.isNested(in: TypeIdentity(module: "Lib", typePath: "Outer", typeFile: "Sources/Lib/A.swift")))
        #expect(inner.isNested(in: TypeIdentity(module: "App", typePath: "Outer", typeFile: "")) == false)
        let elsewhere = TypeIdentity(module: "Lib", typePath: "Outer", typeFile: "Sources/Lib/B.swift")
        #expect(inner.isNested(in: elsewhere) == false)
        #expect(inner.isNested(in: inner) == false)
    }
}
