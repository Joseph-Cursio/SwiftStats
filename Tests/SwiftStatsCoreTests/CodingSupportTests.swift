import Foundation
@testable import SwiftStatsCore
import Testing

/// Unused `Codable` support in outskirts' results (M7, PRD §7.6a): the
/// `CodingKeys` of a type that may be `Codable` through something outside
/// the package, and the overloads of the keyed containers, have a class of
/// their own, since the compiler's own code may use them. On small files
/// with hand-written entries.
@Suite("Codable support")
struct CodingSupportTests {
    /// The entry of the first `CodingKeys` enum in a source.
    private static let keys = UnusedSource.Entry.unused("enum", "enum CodingKeys")
    /// The kind outskirts gives an instance method.
    private static let method = "function.method.instance"
    /// What the USRs of the decoding containers' members start with.
    private static let decoding = ["s:s22KeyedDecodingContainerV3LibE", "s:s30KeyedDecodingContainerProtocolP3LibE"]
    /// The same for the encoding containers.
    private static let encoding = ["s:s22KeyedEncodingContainerV3LibE", "s:s30KeyedEncodingContainerProtocolP3LibE"]

    /// An unused method `name` with the USR `usr`, at a source's first
    /// `func f`.
    private static func overload(_ name: String, _ usr: String) -> UnusedSource.Entry {
        UnusedSource.Entry(written: "func f", kind: method, name: name, usr: usr, hint: "unused")
    }

    @Test("the keys of a type that conforms to something outside the package are Codable support", arguments: [
        "struct Price: FormatStyle { enum CodingKeys: String, CodingKey { case a } }",
        "struct Price {}\nextension Price: Foundation.FormatStyle {}\n"
            + "extension Price { enum CodingKeys: CodingKey { case a } }",
        "struct Outer { struct Price: FormatStyle { private enum CodingKeys: CodingKey { case a } } }",
        "protocol Priced: Sized {}\nprotocol Sized {}\nextension Sized {}\nprotocol Named: Priced, FormatStyle {}\n"
            + "struct Price: Named { enum CodingKeys: CodingKey { case a } }",
        "class Base: NSObject {}\nfinal class Price: Base { enum CodingKeys: CodingKey { case a } }",
        "class Base {}\nextension Base: FormatStyle {}\nclass Price: Base { enum CodingKeys: CodingKey { case a } }",
        "struct Price { enum CodingKeys: CodingKey { case a } }\n#if os(Linux)\nextension Price: Codable {}\n#endif",
        "struct Price: Equatable, Decodable { enum CodingKeys: CodingKey { case a } }",
        "func make() { struct Price: FormatStyle { enum CodingKeys: CodingKey { case a } } }"
    ])
    func keysThatMayBeUsed(source: String) throws {
        #expect(try UnusedSource.classes([Self.keys], in: source) == [.coding])
    }

    @Test("the keys of a type that can't be Codable stay unused", arguments: [
        "struct Price { enum CodingKeys: CodingKey { case a } }",
        "struct Price: Equatable, Sendable { enum CodingKeys: CodingKey { case a } }",
        "protocol Priced: Hashable {}\nstruct Price: Priced { enum CodingKeys: CodingKey { case a } }",
        "protocol Ping: Pong {}\nprotocol Pong: Ping {}\nstruct Price: Ping { enum CodingKeys: CodingKey { case a } }",
        "enum Price: String { case b; enum CodingKeys: CodingKey { case a } }",
        "enum Price: UInt8 { case b; enum CodingKeys: CodingKey { case a } }",
        "protocol Priced: AnyObject {}\nfinal class Price: Priced { enum CodingKeys: CodingKey { case a } }",
        "struct Price: FormatStyle { enum CodingKeys: String { case a } }",
        "enum CodingKeys: CodingKey { case a }\nstruct Price: FormatStyle {}",
        "struct Outer: FormatStyle { struct Price { enum CodingKeys: CodingKey { case a } } }"
    ])
    func keysThatAreUnused(source: String) throws {
        #expect(try UnusedSource.classes([Self.keys], in: source) == [.production])
    }

    @Test("an enum of keys of another name, and keys with another hint, stay production code")
    func otherEnums() throws {
        let source = """
            struct Price: FormatStyle {
                enum PriceKeys: CodingKey { case a }
                enum CodingKeys: CodingKey { case a; enum Nested {} }
            }
            """
        let redundant = UnusedSource.Entry(
            written: Self.keys.written,
            kind: Self.keys.kind,
            name: Self.keys.name,
            usr: Self.keys.usr,
            hint: "redundantPublicAccessibility"
        )
        let others = [UnusedSource.Entry.unused("enum", "enum PriceKeys"), .unused("enum", "enum Nested"), redundant]

        #expect(try UnusedSource.classes(others, in: source) == [.production, .production, .production])
    }

    @Test("the overloads the compiler's own code picks on a keyed container are Codable support")
    func overloads() throws {
        let decoders = ["decode(_:forKey:)", "decodeIfPresent(_:forKey:)"].flatMap { name in
            Self.decoding.map { Self.overload(name, $0 + "6decodeyyF") }
        }
        let encoders = ["encode(_:forKey:)", "encodeIfPresent(_:forKey:)"].flatMap { name in
            Self.encoding.map { Self.overload(name, $0 + "6encodeyyF") }
        }

        let source = "extension KeyedDecodingContainer { func f() {} }"
        let classes = try UnusedSource.classes(decoders + encoders, in: source)

        #expect(classes == Array(repeating: .coding, count: 8))
    }

    @Test("another signature, the other container and a type of the package's own stay production code")
    func otherMethods() throws {
        let others = [
            Self.overload("decode(_:orZeroForKey:)", Self.decoding[0] + "6decodeyyF"),
            Self.overload("decode(_:forKey:)", Self.encoding[0] + "6decodeyyF"),
            Self.overload("encode(_:forKey:)", Self.decoding[0] + "6encodeyyF"),
            Self.overload("decode(_:forKey:)", "s:3Lib22KeyedDecodingContainerV6decodeyyF"),
            Self.overload("decode(_:forKey:)", "s:s24UnkeyedDecodingContainerP3LibE6decodeyyF")
        ]

        let classes = try UnusedSource.classes(others, in: "extension KeyedDecodingContainer { func f() {} }")

        #expect(classes == Array(repeating: .production, count: others.count))
    }

    @Test("Codable support is the reason given before a mark, and a changed file's before that")
    func order() throws {
        let source = "extension KeyedDecodingContainer {\n"
            + "    func f() {} // swiftlint:disable:this unused_declaration\n}"
        let made = try UnusedSource(source)
        defer { made.remove() }
        let overload = Self.overload("decode(_:forKey:)", Self.decoding[0] + "6decodeyyF")

        #expect(try made.entries([overload], changed: false).map(\.entryClass) == [.coding])
        #expect(try made.entries([overload], changed: true).map(\.entryClass) == [.fileChanged])
    }

    @Test("left-out keys cover no record and no dead lines; the same keys in a plain type cover their initializer")
    func covers() throws {
        let source = { (conformance: String) in
            """
            struct Price: \(conformance) {
                enum CodingKeys: CodingKey {
                    case a
                    init?(stringValue: String) { nil }
                }
            }
            """
        }
        let left = try UnusedSource(source("FormatStyle"))
        defer { left.remove() }
        let listed = try UnusedSource(source("Equatable"))
        defer { listed.remove() }

        let leftOut = try left.report([Self.keys])
        let dead = try listed.report([Self.keys])

        #expect(leftOut.records.isEmpty)
        #expect(leftOut.deadLines["roots"]?.isEmpty == true)
        #expect(leftOut.declarations.map(\.isUnusedProduction) == [false])
        #expect(leftOut.dropped["roots"]?.coding == 1 && leftOut.dropped["roots"]?.marked == 0)
        #expect(dead.records.count == 1)
        #expect(dead.deadLines["roots"] == ["Lib": 4])
        #expect(dead.dropped["roots"]?.coding == 0)
    }

    @Test("the new classes read back from the store's rows, and the counts follow from them")
    func stored() throws {
        let made = try UnusedSource("""
            struct Price: FormatStyle { enum CodingKeys: CodingKey { case a } }
            func kept() {} // swiftlint:disable:this unused_declaration
            """)
        defer { made.remove() }
        let report = try made.report([Self.keys, .unused("function.free", "func kept")])

        let read = try DeadCodeRows(report, collectedAt: "2026-12-27T00:00:00Z", snapshotId: 1).stored.report

        #expect(read == report)
        #expect(read.declarations.map(\.entryClass) == [.coding, .marked])
        #expect(read.dropped["roots"]?.coding == 1 && read.dropped["roots"]?.marked == 1)
    }

    @Test("a scan gives the classing its types and its files' comments")
    func scanned() async throws {
        let file = "Sources/IndexCore/Unused.swift"
        let added = """
            struct Price: FormatStyle {
                enum CodingKeys: CodingKey { case a }
            }
            func kept() {} // swiftlint:disable:this unused_declaration

            """
        let scenario = try FakePeriphery.editing(try FakePeriphery.recorded(), .roots) { entries in
            entries + [
                FakePeriphery.unusedEntry(kind: "enum", name: "CodingKeys", ids: ["s:a"], location: file + ":15:10"),
                FakePeriphery.unusedEntry(kind: "function.free", name: "kept()", ids: ["s:b"], location: file + ":17:6")
            ]
        }
        let fake = try FakePeriphery.make(scenario)
        defer { fake.remove() }
        var scan = try IndexFixtureScan()
        scan.extra = fake.configuration
        scan.prepare = { fixture in
            let url = fixture.package.root.appendingPathComponent(file)
            try Data((try String(contentsOf: url, encoding: .utf8) + added).utf8).write(to: url)
        }

        try await scan.run { _, outcome in
            let dead = try #require(outcome.report.deadCode)
            #expect(dead.declarations.filter { $0.run == .roots }.suffix(2).map(\.entryClass) == [.coding, .marked])
        }
    }
}
