@testable import SwiftStatsCore
import Testing

/// The access of an extension's members when it, or another extension of
/// its type, spells the type another way, and when an `#if` nests a name in
/// that type (PRD §7.5). The level of each case was asked of swiftc 6.4.4.
extension FunctionAccessTests {
    /// The file with the private `Coin`, whose extension each case writes.
    private static let table = """
        struct Table<T> {}
        struct Row<T, U> {}
        struct Outer<T> { struct Inner {} }
        private struct Coin {}
        private struct U {}

        """

    /// The access of `total` in `extension <text>`, in a file with `Coin`,
    /// by its record, whichever of the file and one of `other` is first.
    private static func access(of text: String, beside other: String) throws -> [FunctionAccess] {
        let files = [
            ("Sources/Lib/A.swift", table + "extension \(text) { func total() {} }\n"),
            ("Sources/Lib/B.swift", other + "\n")
        ]
        return try [files, files.reversed()].map { ordered in
            let records = CollectorHarness.collect(files: ordered.map { (path: $0.0, source: $0.1) })
            return try #require(records.first { $0.name == "total" }).access
        }
    }

    @Test("a name nested in the type under another spelling hides the file's private type", arguments: [
        ("Table where T == Coin", "extension Lib.Table { typealias Coin = Int }"),
        ("Table where T == Coin", "extension Lib::Table { typealias Coin = Int }"),
        ("Table where T == Coin", "extension `Table` { typealias Coin = Int }"),
        ("Table where T == Coin", "typealias Desk = Table\nextension Desk { typealias Coin = Int }"),
        ("Table where T == Coin", "typealias Desk<T> = Lib.Table<T>\nextension Desk { typealias Coin = Int }"),
        ("Table where T == Coin", "typealias IntDesk = Table<Int>\nextension IntDesk { typealias Coin = Int }"),
        ("Lib.Table where T == Coin", "extension Table { typealias Coin = Int }"),
        ("Lib::Table where T == Coin", "extension Table { typealias Coin = Int }"),
        ("Desk where T == Coin", "typealias Desk = Table\nextension Table { typealias Coin = Int }"),
        ("Desk where T == U", "typealias Desk = Row"),
        (
            "Desk where T == Coin",
            "enum Space { typealias Way = Table }\ntypealias Desk = Space.Way\nextension Table { typealias Coin = Int }"
        ),
        (
            "Desk where T == Coin",
            """
            enum Space { typealias Way = Table; enum Deep { typealias Desk = Way } }
            typealias Desk = Space.Deep.Desk
            extension Desk { typealias Coin = Int }
            """
        ),
        ("Side where T == Coin", "typealias Side<T> = Outer<T>.Inner\nextension Outer.Inner { typealias Coin = Int }"),
        (
            "Table.Slot where T == Coin",
            "typealias Desk = Table\nextension Desk { struct Slot {} }\nextension Table.Slot { typealias Coin = Int }"
        ),
        ("Table where T == Coin", "public enum Lib {}\nextension Lib::Table { typealias Coin = Int }"),
        ("Array where Element == Coin", "extension Swift.Array { typealias Coin = Int }"),
        ("Array where Element == Coin", "typealias List = Array\nextension List { typealias Coin = Int }"),
        ("Array where Element == Coin", "typealias Ints = [Int]\nextension Ints { typealias Coin = Int }"),
        ("Kept where Coin == Int", "protocol Keep { associatedtype Coin }\ntypealias Kept = Keep")
    ])
    func nestedUnderAnotherSpelling(extended: String, other: String) throws {
        #expect(try Self.access(of: extended, beside: other) == [.internal, .internal])
    }

    @Test("a private type counts on either side, however the extension spells a known type", arguments: [
        ("Lib.Table where Coin == T", ""),
        ("Desk where Coin == T", "typealias Desk = Table"),
        ("List where Coin == Element", "typealias List = Array"),
        ("Table where T == Coin", "typealias Desk = Row\nextension Desk { typealias Coin = Int }"),
        ("Table where T == Coin", "enum Lib { struct Table<T> {} }\nextension Lib.Table { typealias Coin = Int }"),
        ("Table where T == Coin", "typealias Desk = Table\nextension Desk { private typealias Coin = Int }"),
        (
            "Table where T == Coin",
            "private typealias Desk = Table\nprivate extension Desk { typealias Coin = Int }"
        )
    ])
    func requiredUnderAnotherSpelling(extended: String, other: String) throws {
        #expect(try Self.access(of: extended, beside: other) == [.fileprivate, .fileprivate])
    }

    @Test("a name the file nests privately counts, however it and the extension spell the type", arguments: [
        ("extension Table { fileprivate typealias Coin = Int }", "Desk where T == Coin", FunctionAccess.fileprivate),
        ("extension Desk { fileprivate typealias Coin = Int }", "Table where T == Coin", .fileprivate),
        ("extension Table { private struct Token {} }", "Desk where T == Token", .fileprivate),
        ("private extension Table { enum Space { struct Token {} } }", "Desk where T == Space.Token", .fileprivate),
        ("extension Table { fileprivate typealias Coin = Slot }", "Desk where T == Coin.Token", .internal),
        ("extension Table { struct Token {} }", "Desk where T == Token", .internal),
        ("extension Array { fileprivate typealias Coin = Int }", "Swift.Array where Element == Coin", .fileprivate)
    ])
    func nestedPrivately(nesting: String, extended: String, expected: FunctionAccess) throws {
        let types = Self.table + "typealias Desk = Table\nstruct Slot { struct Token {} }\n"
        let source = types + nesting + "\nextension \(extended) { func total() {} }\n"
        #expect(try #require(CollectorHarness.collect(source).last).access == expected)
    }

    @Test("another file's private typealias, or two of one name that differ, name nothing", arguments: [
        "private typealias Desk = Table\nextension Table { typealias Coin = Int }",
        """
        #if FLAG
        typealias Desk = Table
        #else
        typealias Desk = Row
        #endif
        extension Table { typealias Coin = Int }
        """,
        "typealias Desk = Way\ntypealias Way = Desk\nextension Table { typealias Coin = Int }"
    ])
    func unknownSpelling(other: String) throws {
        #expect(try Self.access(of: "Desk where T == Coin", beside: other) == [.fileprivate, .fileprivate])
    }

    @Test("a name nested under an #if doesn't count in a branch compiled only without it", arguments: [
        ("#if FLAG\nextension Table { typealias Coin = Int }\n#else\n@\n#endif", FunctionAccess.fileprivate),
        ("#if FLAG\n@\n#else\nextension Table { typealias Coin = Int }\n#endif", .fileprivate),
        ("#if FLAG\n#elseif DEBUG\nextension Table { typealias Coin = Int }\n#else\n@\n#endif", .fileprivate),
        ("#if FLAG\nextension Table { typealias Coin = Int }\n#endif\n#if !FLAG\n@\n#endif", .fileprivate),
        ("#if FLAG\nextension Table { typealias Coin = Int }\n#endif\n#if !(FLAG)\n@\n#endif", .fileprivate),
        ("extension Table {\n#if FLAG\ntypealias Coin = Int\n#endif\n}\n#if !FLAG\n@\n#endif", .fileprivate),
        ("#if FLAG\nextension Table { typealias Coin = Int }\n@\n#endif", .internal),
        ("#if FLAG\nextension Table { typealias Coin = Int }\n#endif\n#if FLAG\n@\n#endif", .internal),
        ("#if FLAG\nextension Table { typealias Coin = Int }\n#endif\n#if DEBUG\n@\n#endif", .internal),
        ("#if FLAG\nextension Table { typealias Coin = Int }\n#endif\n@", .internal)
    ])
    func nestedUnderCondition(source: String, expected: FunctionAccess) throws {
        let text = source.replacing("@", with: "extension Table where T == Coin { func total() {} }")
        let record = try #require(CollectorHarness.collect(Self.table + text + "\n").last)
        #expect(record.access == expected)
    }

    @Test("a name nested privately in a branch of an #if doesn't count in another")
    func nestedPrivatelyUnderCondition() throws {
        let nesting = "typealias Desk = Table\n#if FLAG\nextension Table { fileprivate typealias Coin = Int }\n"
        let shared = "extension Table { typealias Coin = Int }\n"
        let total = "extension Desk where T == Coin { func total() {} }\n"
        for (rest, expected) in [("#else\n" + shared, FunctionAccess.internal), ("", .fileprivate)] {
            let source = Self.table + nesting + rest + total + "#endif\n"
            #expect(try #require(CollectorHarness.collect(source).last).access == expected)
        }
    }

    @Test("a typealias in an extension of a nested type names nothing of the types around that", arguments: [
        ("extension A.B { typealias Pick = S }", "A.B.Pick", FunctionAccess.public),
        ("extension A.B { enum C { typealias Pick = S } }", "A.B.C.Pick", .public),
        ("extension A { enum C { typealias Pick = S } }", "A.C.Pick", .internal),
        ("extension A { typealias Pick = S }", "A.Pick", .internal)
    ])
    func aliasInExtension(declared: String, extended: String, expected: FunctionAccess) throws {
        let types = "enum A { struct S {}; enum B {} }\npublic struct S {}\n"
        let source = types + declared + "\nextension \(extended) { public func total() {} }\n"
        #expect(try #require(CollectorHarness.collect(source).last).access == expected)
    }

    @Test("a type caps its members in an extension that spells it another way", arguments: [
        ("extension Lib.Plain { public func total() {} }", FunctionAccess.internal),
        ("typealias Desk = Plain\nextension Desk { public func total() {} }", .internal),
        ("extension Lib.Hidden { func total() {} }", .fileprivate),
        ("private typealias Desk = Hidden\nextension Desk { func total() {} }", .fileprivate),
        ("private typealias Desk = Shown\nextension Desk { public func total() {} }", .public),
        (
            """
            struct Leaf {}
            public struct Table {}
            typealias Desk = Table
            extension Desk { public typealias Sub = Leaf }
            extension Table.Sub { public func total() {} }
            """,
            .internal
        ),
        ("struct Lib {}\nextension Lib::Plain { public func total() {} }", .internal)
    ])
    func cappedUnderAnotherSpelling(source: String, expected: FunctionAccess) throws {
        let types = "struct Plain {}\nprivate struct Hidden {}\npublic struct Shown {}\n"
        #expect(try #require(CollectorHarness.collect(types + source + "\n").last).access == expected)
        let declaration = try #require(CollectorHarness.declarations(types + source + "\n").last)
        #expect(FunctionAccess(declaration.access) == expected)
    }

    @Test("a type of the module's called like one of the standard library's caps only its own extensions", arguments: [
        ("extension Array { public func total() {} }", FunctionAccess.internal),
        ("extension Swift.Array { public func total() {} }", .public),
        ("extension [Int] { public func total() {} }", .public),
        ("typealias Ints = [Int]\nextension Ints { public func total() {} }", .public),
        ("extension [Int: Int] { public func total() {} }", .public),
        ("extension Int? { public func total() {} }", .public)
    ])
    func ownStandardName(source: String, expected: FunctionAccess) throws {
        let types = "struct Array {}\nstruct Dictionary {}\nstruct Optional {}\n"
        #expect(try #require(CollectorHarness.collect(types + source + "\n").last).access == expected)
    }
}
