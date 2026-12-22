import Foundation
@testable import SwiftStatsCore
import Testing

/// Type mentions' site classes from SwiftStats' parse (M7b, design §5.3),
/// on small parsed sources with hand-made occurrences: each class, their
/// precedence, the member lookup behind an expression qualifier, the byte
/// order mark's shift, and the mentions whose token isn't found.
@Suite("Reference sites")
struct ReferenceSiteTests {
    /// An occurrence of a member name in a source: its `ordinal`-th (from
    /// 0) `name`, of the symbol `usr` of `kind`.
    struct Member {
        /// The name.
        let name: String
        /// Which of the source's spellings of it.
        let ordinal: Int
        /// The symbol.
        let usr: String
        /// Its kind, raw.
        let kind: Int
    }

    /// A mention whose token isn't found: its file, name and position.
    private struct Miss {
        /// The file.
        let file: String
        /// The name.
        let name: String
        /// The position.
        let position: SourcePosition
    }

    /// The file every source is parsed as.
    static let path = "Sources/M/File.swift"
    /// The package types' USRs the member lookup knows.
    private static let packageTypes: Set<String> = ["s:Item", "s:Inner", "s:Middle"]
    /// The constructors of package types the member lookup knows.
    private static let constructors: Set<String> = ["s:InnerInit"]

    /// `source` parsed as `path`, with a byte order mark before it when
    /// `marked`.
    static func parsed(_ source: String, marked: Bool) throws -> ParsedFile {
        let bytes = (marked ? [0xEF, 0xBB, 0xBF] : []) + Array(source.utf8)
        return try #require(SourceDecoding.parsedFile(Data(bytes), path: path))
    }

    /// The position of the `ordinal`-th (from 0) `name` in `source`, its
    /// line-1 column moved by `shift` bytes.
    static func position(
        of name: String,
        _ ordinal: Int,
        in source: String,
        shift: Int
    ) throws -> SourcePosition {
        var found = 0
        for (index, line) in source.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            var rest = Substring(line)
            var consumed = 0
            while let range = rest.range(of: name) {
                let column = consumed + rest[..<range.lowerBound].utf8.count + 1
                if found == ordinal {
                    return SourcePosition(line: index + 1, column: column + (index == 0 ? shift : 0))
                }
                found += 1
                consumed = column - 1 + name.utf8.count
                rest = rest[range.upperBound...]
            }
        }
        throw IndexFixtureScanError(description: "the source holds no \(name) number \(ordinal)")
    }

    /// A reference to `usr`, named `name`, of `kind`, at `position`.
    static func occurrence(
        _ name: String,
        usr: String,
        kind: Int,
        at position: SourcePosition
    ) -> IndexOccurrenceFact {
        IndexOccurrenceFact(
            line: position.line,
            column: position.column,
            roles: IndexSymbolKind.Role.reference,
            usr: SpelledName(usr),
            name: name,
            kind: kind,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0,
            relations: []
        )
    }

    /// The site of each `(name, ordinal)` mention in `source` (a file with
    /// a byte order mark when `marked`), the file's other occurrences
    /// `members` (name, ordinal, USR, kind).
    static func sites(
        _ mentions: [(String, Int)],
        in source: String,
        marked: Bool,
        members: [Member]
    ) throws -> [ReferenceSite?] {
        let file = try parsed(source, marked: marked)
        let shift = marked ? ParsedFile.byteOrderMarkLength : 0
        let occurrences = try members.map { member in
            occurrence(
                member.name,
                usr: member.usr,
                kind: member.kind,
                at: try position(of: member.name, member.ordinal, in: source, shift: shift)
            )
        }
        var classifier = ReferenceSite.Classifier(parsed: [path: file], occurrences: [path: occurrences]) { held in
            Self.packageTypes.contains(held.usr.text)
                || held.kind == IndexSymbolKind.constructor && Self.constructors.contains(held.usr.text)
        }
        return try mentions.map { name, ordinal in
            let mention = occurrence(
                name,
                usr: "s:" + name,
                kind: IndexSymbolKind.struct,
                at: try position(of: name, ordinal, in: source, shift: shift)
            )
            return classifier.site(of: OccurrenceFacts.Located(file: path, occurrence: mention))
        }
    }

    @Test("""
        a type qualifying a member type is a qualifier, also inside generic arguments; the member type, a \
        plain type and a member type inside another type's generic arguments aren't
        """)
    func typeQualifiers() throws {
        let source = """
            struct Checkout {
                let item: Shop.Item
                let plain: Shop
                let nested: Array<Shop.Item>.Index
            }
            """
        let found = try Self.sites(
            [("Shop", 0), ("Shop", 1), ("Shop", 2), ("Item", 0), ("Item", 1)],
            in: source,
            marked: false,
            members: []
        )
        #expect(found == [.qualifier, .plain, .qualifier, .plain, .plain])
    }

    @Test("""
        in an expression, a base whose member is a package type or a constructor of one is a qualifier, \
        specialized or not; a static method or property, or a member with no such occurrence, isn't
        """)
    func expressionQualifiers() throws {
        let source = """
            let one = Shop.Item()
            let two = Shop.Item.self
            let three = Shop.open()
            let four = Shop.shared
            let five = Box<Int>.Inner()
            let six = Shop.Item()
            """
        let found = try Self.sites(
            [("Shop", 0), ("Shop", 1), ("Shop", 2), ("Shop", 3), ("Box", 0), ("Shop", 4)],
            in: source,
            marked: false,
            members: [
                Member(name: "Item", ordinal: 0, usr: "s:Item", kind: IndexSymbolKind.struct),
                Member(name: "Item", ordinal: 1, usr: "s:Item", kind: IndexSymbolKind.struct),
                Member(name: "open", ordinal: 0, usr: "s:open", kind: IndexSymbolKind.staticMethod),
                Member(name: "shared", ordinal: 0, usr: "s:shared", kind: IndexSymbolKind.staticProperty),
                Member(name: "Inner", ordinal: 0, usr: "s:InnerInit", kind: IndexSymbolKind.constructor),
                Member(name: "Item", ordinal: 2, usr: "s:Other", kind: IndexSymbolKind.struct)
            ]
        )
        #expect(found == [.qualifier, .qualifier, .plain, .plain, .qualifier, .plain])
    }

    @Test("""
        a function's or enum case's default value and an attribute's arguments are signatures, a qualifier \
        there first; a parameter's type and a body aren't
        """)
    func signatures() throws {
        let source = """
            struct Gate {
                func open(policy: Policy = Defaults.policy) -> Bool { true }
                func shut(item: Shop.Item = Shop.Item()) -> Bool { true }
            }
            enum Event {
                case opened(policy: Policy = Defaults.policy)
            }
            @Marker(Defaults.self) func marked() {}
            func body() { let policy = Defaults.policy }
            """
        let found = try Self.sites(
            [
                ("Defaults", 0), ("Policy", 0), ("Shop", 0), ("Shop", 1), ("Defaults", 1), ("Defaults", 2),
                ("Defaults", 3)
            ],
            in: source,
            marked: false,
            members: [Member(name: "Item", ordinal: 1, usr: "s:Item", kind: IndexSymbolKind.struct)]
        )
        #expect(found == [.signature, .plain, .qualifier, .qualifier, .signature, .signature, .plain])
    }

    @Test("""
        an extended type's generic arguments and an extension's where clause are its head; the extended \
        type's own name and the members aren't, and a qualifier in the head comes first
        """)
    func extensionHeads() throws {
        let source = """
            extension Holder<Badge> {
                func made() -> Badge { Badge() }
            }
            extension Wrapper where Payload == Token {}
            extension Outer<Badge>.Inner {}
            """
        let found = try Self.sites(
            [("Badge", 0), ("Holder", 0), ("Badge", 1), ("Badge", 2), ("Token", 0), ("Badge", 3), ("Outer", 0)],
            in: source,
            marked: false,
            members: []
        )
        #expect(found == [.extensionHead, .plain, .plain, .plain, .extensionHead, .extensionHead, .qualifier])
    }

    @Test("""
        on line 1 of a file with a byte order mark the index's columns carry its 3 bytes: the qualifier is \
        found there, and not 3 bytes earlier; a backticked name is its name
        """)
    func byteOrderMark() throws {
        let source = "struct A { let item: Shop.Item; let other: `Shop`.Item }"
        #expect(try Self.sites([("Shop", 0)], in: source, marked: true, members: []) == [.qualifier])
        #expect(try Self.sites([("Shop", 0)], in: source, marked: false, members: []) == [.qualifier])
        let file = try Self.parsed(source, marked: true)
        let start = try Self.position(of: "Shop", 0, in: source, shift: 0)
        var classifier = ReferenceSite.Classifier(parsed: [Self.path: file], occurrences: [:]) { _ in false }
        let unshifted = Self.occurrence("Shop", usr: "s:Shop", kind: IndexSymbolKind.struct, at: start)
        #expect(classifier.site(of: OccurrenceFacts.Located(file: Self.path, occurrence: unshifted)) == nil)
        let backticked = try Self.position(of: "`Shop`", 0, in: source, shift: ParsedFile.byteOrderMarkLength)
        let escaped = Self.occurrence("Shop", usr: "s:Shop", kind: IndexSymbolKind.struct, at: backticked)
        #expect(classifier.site(of: OccurrenceFacts.Located(file: Self.path, occurrence: escaped)) == .qualifier)
    }

    @Test("""
        a mention isn't found when its token spells another name, its position lies past the text or on \
        trivia, or its file wasn't parsed
        """)
    func notFound() throws {
        let source = "struct A {\n    let item: Shop.Item\n}\n"
        let file = try Self.parsed(source, marked: false)
        var classifier = ReferenceSite.Classifier(parsed: [Self.path: file], occurrences: [:]) { _ in false }
        let shop = try Self.position(of: "Shop", 0, in: source, shift: 0)
        let misses = [
            Miss(file: Self.path, name: "Other", position: shop),
            Miss(file: Self.path, name: "Shop", position: SourcePosition(line: 99, column: 1)),
            Miss(file: Self.path, name: "Shop", position: SourcePosition(line: 4, column: 30)),
            Miss(file: Self.path, name: "Shop", position: SourcePosition(line: shop.line, column: shop.column - 1)),
            Miss(file: "Sources/M/Unparsed.swift", name: "Shop", position: shop)
        ]
        for miss in misses {
            let mention = Self.occurrence(miss.name, usr: "s:Shop", kind: IndexSymbolKind.struct, at: miss.position)
            #expect(classifier.site(of: OccurrenceFacts.Located(file: miss.file, occurrence: mention)) == nil)
        }
        let found = Self.occurrence("Shop", usr: "s:Shop", kind: IndexSymbolKind.struct, at: shop)
        #expect(classifier.site(of: OccurrenceFacts.Located(file: Self.path, occurrence: found)) == .qualifier)
    }

    @Test("a tree offset's position is the inverse of a position's offset, line breaks and a BOM's shift included")
    func positionOfOffset() throws {
        let source = "let a = 1\r\nlet \u{E9} = 2\rlet b = 3\nlet c = 4"
        let plain = try Self.parsed(source, marked: false)
        let marked = ParsedFile(
            path: "Bom.swift",
            source: source,
            tree: plain.tree,
            hasByteOrderMark: true,
            sha256: plain.sha256
        )
        let offsets = TreeOffsets([plain, marked])
        for offset in 0 ..< source.utf8.count {
            for file in [Self.path, "Bom.swift"] {
                let position = try #require(offsets.position(ofOffset: offset, in: file))
                #expect(offsets.offset(of: position, in: file) == offset)
            }
        }
        #expect(offsets.position(ofOffset: 0, in: "Bom.swift") == SourcePosition(line: 1, column: 4))
        #expect(offsets.position(ofOffset: 11, in: "Bom.swift") == SourcePosition(line: 2, column: 1))
        #expect(offsets.position(ofOffset: 22, in: Self.path) == SourcePosition(line: 3, column: 1))
        #expect(offsets.position(ofOffset: 21, in: Self.path) == SourcePosition(line: 2, column: 11))
        #expect(offsets.position(ofOffset: -1, in: Self.path) == nil)
        #expect(offsets.position(ofOffset: 0, in: "Other.swift") == nil)
    }
}
