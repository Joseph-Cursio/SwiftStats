@testable import SwiftStatsCore
import Testing

/// Types inside a macro's closure that is itself inside a type (M7, design
/// §4.3): the scan has no record of them, so the innermost record holding
/// one is the type around the macro, whose own it isn't. Hand-made type
/// definitions, named and placed as Swift 6.4 indexes them.
@Suite("Types in a macro's closure inside a type")
struct MacroClosureTypeTests {
    /// The file of every source.
    private static let file = "Sources/Lib/File.swift"
    /// `É` and `e` in one scalar, and `E` with a combining accent.
    private static let spellings = ["\u{C9}cho", "E\u{301}cho"]

    /// The definition of the struct `usr` named `name` at `line` and
    /// `column`.
    private static func definition(_ usr: String, _ name: String, _ line: Int, _ column: Int) -> IndexOccurrenceFact {
        IndexOccurrenceFact(
            line: line,
            column: column,
            roles: IndexSymbolKind.Role.definition,
            usr: SpelledName(usr),
            name: name,
            kind: IndexSymbolKind.struct,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0,
            relations: []
        )
    }

    /// The ownership `definitions` give, placed on `source`'s types.
    private static func ownership(_ source: String, _ definitions: [IndexOccurrenceFact]) -> TypeOwnership {
        TypeOwnership(
            facts: OccurrenceFacts(occurrences: [file: definitions], targets: [file: "Lib"], joinable: [file]),
            records: CollectorHarness.types(source),
            fileScopedTypes: [:],
            testModules: [],
            joinable: [file]
        )
    }

    @Test("a type in the closure isn't the type around the macro, whatever its name, and the warning names it")
    func insideAType() throws {
        let source = """
            struct Host {
                #Preview {
                    struct Wrap {}
                    struct Host {}
                }
            }
            """
        let ownership = Self.ownership(source, [
            Self.definition("s:4Wrap", "Wrap", 3, 16), Self.definition("s:9InnerHost", "Host", 4, 16),
            Self.definition("s:4Host", "Host", 1, 8)
        ])

        #expect(ownership.types.mapValues(\.identity.typePath) == ["s:4Host": "Host"])
        #expect(ownership.owner(ofRecord: 0) == "s:4Host")
        #expect(ownership.unplaced.map(\.occurrence.usr) == ["s:4Wrap", "s:9InnerHost"])
        let warning = try #require(IndexCoupling.unplacedWarning(ownership.unplaced))
        #expect(warning.message.hasSuffix(": Wrap (\(Self.file):3), Host (\(Self.file):4)"))
    }

    @Test("a file two targets build gives one record a type of each, defined at one place")
    func twoTargets() {
        let ownership = Self.ownership("struct Host {}\n", [
            Self.definition("s:3One4HostV", "Host", 1, 8), Self.definition("s:3Two4HostV", "Host", 1, 8)
        ])

        #expect(Set(ownership.types.keys) == ["s:3One4HostV", "s:3Two4HostV"])
        #expect(ownership.unplaced.isEmpty)
    }

    @Test("a type whose name is escaped, holds a dot, or is nested in one is placed by the name the index gives it")
    func escapedNames() {
        let source = """
            struct `Default` {
                struct `v1.0` {
                    struct Plain {}
                }
            }
            """
        let ownership = Self.ownership(source, [
            Self.definition("s:1", "Default", 1, 8), Self.definition("s:2", "v1.0", 2, 12),
            Self.definition("s:3", "Plain", 3, 16)
        ])

        #expect(ownership.types.mapValues(\.identity.typePath) == [
            "s:1": "`Default`", "s:2": "`Default`.`v1.0`", "s:3": "`Default`.`v1.0`.Plain"
        ])
        #expect(ownership.unplaced.isEmpty)
    }

    @Test("names are compared by their bytes, as Swift compares them", arguments: spellings, spellings)
    func spelledNames(written: String, indexed: String) {
        let ownership = Self.ownership("struct \(written) {}\n", [Self.definition("s:1", indexed, 1, 8)])
        let isSame = written.utf8.elementsEqual(indexed.utf8)

        #expect(ownership.types.isEmpty != isSame)
        #expect(ownership.unplaced.isEmpty == isSame)
    }
}
