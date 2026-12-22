@testable import SwiftStatsCore
import Testing

/// The USR join's rules on hand-built snapshots (M7, design §3.1-§3.5), each
/// input the smallest that tells a rule from a near miss of it: the
/// innermost record holding a definition, the file a unit's records are
/// filed under, a record's earliest definition of its USR, a definition the
/// innermost record isn't compatible with, and records of several USRs;
/// `USRJoinRuleTests+Getters.swift` has a subscript's getters and the
/// order definitions with no record are listed in.
@Suite("USR join rules")
struct USRJoinRuleTests {
    /// An accessor record's name, keyword and parent's key.
    struct Accessor {
        /// Its name: `subscript` for a subscript's explicit accessor.
        let name: String
        /// Its keyword: `get`, `set`, ...
        let keyword: String
        /// The key of the declaration it is an accessor of.
        let parent: String
    }

    /// The file every record and definition lies in.
    static let file = "Sources/Lib/Join.swift"
    /// The lines each of `severalUSRs`' records takes, a blank one after it
    /// included.
    static let recordLines = 4
    /// How many records `severalUSRs` gives two USRs each. The join walks
    /// them out of a dictionary, whose order Swift's per-process hash seed
    /// makes random from run to run, any order of the keys possible; a
    /// sort of their listings by anything but key (a mutant making the key
    /// order's comparison `!=` listed them in the reverse of that order,
    /// when the order was `String <`) can only match key order
    /// by chance, so no input catches it in every run. Twenty records make
    /// that chance 1/20!, about 4 * 10^-19 a run (six made it 1 in 720).
    static let severalRecords = 20

    /// A production record of `file` keyed `key`, of `kind`, over `range`,
    /// an accessor when `accessor` says so.
    static func record(_ key: String, kind: FunctionKind, range: SourceSpan, accessor: Accessor?) -> FunctionRecord {
        FunctionRecord(
            key: key,
            module: "Lib",
            kind: kind,
            name: accessor?.name ?? "f",
            accessorKind: accessor?.keyword,
            file: file,
            range: range,
            strippedLines: range.end.line - range.start.line + 1,
            bodyLines: 1,
            parameterCount: 0,
            isDocumented: false,
            isAsync: false,
            bodyHash: "0a0a0a0a0a0a0a0a",
            parentKey: accessor?.parent,
            ifConfig: nil,
            role: .production,
            access: .internal
        )
    }

    /// A function record keyed `key` over `range`.
    static func function(_ key: String, _ range: SourceSpan) -> FunctionRecord {
        record(key, kind: .function, range: range, accessor: nil)
    }

    /// A span from `start` to `end`, each a line and a column.
    static func span(_ start: (Int, Int), _ end: (Int, Int)) -> SourceSpan {
        SourceSpan(
            start: SourcePosition(line: start.0, column: start.1),
            end: SourcePosition(line: end.0, column: end.1)
        )
    }

    /// A relation of `roles` to the subscript-like symbol `usr`.
    static func relation(_ roles: UInt64, to usr: String) -> IndexOccurrenceFact.Relation {
        IndexOccurrenceFact.Relation(
            roles: roles,
            usr: SpelledName(usr),
            name: usr,
            kind: IndexSymbolKind.instanceProperty,
            subkind: IndexSymbolKind.Subkind.swiftSubscript,
            properties: 0
        )
    }

    /// A definition of `usr` at `line` and `column`, a symbol of `kind` and
    /// `subkind`, related as `relations` say.
    static func definition(
        _ usr: String,
        at place: (line: Int, column: Int),
        kind: Int,
        subkind: Int,
        relations: [IndexOccurrenceFact.Relation]
    ) -> IndexOccurrenceFact {
        IndexOccurrenceFact(
            line: place.line,
            column: place.column,
            roles: IndexSymbolKind.Role.definition,
            usr: SpelledName(usr),
            name: usr,
            kind: kind,
            subkind: subkind,
            properties: 0,
            relations: relations
        )
    }

    /// A definition of the method `usr` at `line` and `column`.
    static func method(_ usr: String, at place: (line: Int, column: Int)) -> IndexOccurrenceFact {
        definition(
            usr,
            at: place,
            kind: IndexSymbolKind.instanceMethod,
            subkind: IndexSymbolKind.Subkind.plain,
            relations: []
        )
    }

    /// A snapshot of kept units, each its main file and its records' names,
    /// and of `records`.
    static func snapshot(units: [(path: String, records: [String])], records: [IndexSnapshot.Record]) -> IndexSnapshot {
        IndexSnapshot(
            units: units.enumerated().map { offset, unit in
                IndexSnapshot.Unit(
                    name: "U\(offset).o",
                    unitClass: .kept,
                    module: "Lib",
                    isPackageModule: true,
                    path: unit.path,
                    triple: "arm64-apple-macosx14.0",
                    records: unit.records,
                    moduleDependencies: []
                )
            },
            records: records
        )
    }

    /// A snapshot of one unit of `file` naming one record of `file` that
    /// holds `occurrences`.
    static func snapshot(_ occurrences: [IndexOccurrenceFact]) -> IndexSnapshot {
        let record = IndexSnapshot.Record(name: "R", path: file, occurrences: occurrences)
        return snapshot(units: [(file, ["R"])], records: [record])
    }

    /// `listings` as `kind usr key subreason` texts, `-` for none.
    static func shown(_ listings: [USRListing]) -> [String] {
        listings.map { "\($0.kind.rawValue) \($0.usr ?? "-") \($0.key ?? "-") \($0.subreason?.rawValue ?? "-")" }
    }

    @Test("""
        the innermost record holding a position starts last, then ends first, then has the least key, though \
        records sharing its end, or the inner one, are listed first
        """)
    func innermostRule() {
        let outer = Self.function("Lib::func a()", Self.span((2, 1), (6, 2)))
        let endTwin = Self.function("Lib::func b()", Self.span((2, 5), (6, 2)))
        let inner = Self.function("Lib::func b()", Self.span((3, 5), (4, 6)))
        let first = Self.function("Lib::func a()", Self.span((2, 1), (2, 13)))
        let second = Self.function("Lib::func b()", Self.span((2, 1), (2, 13)))

        let sharingEnd = USRJoin.innermost(of: [outer, endTwin], holding: SourcePosition(line: 4, column: 1))
        let innerFirst = USRJoin.innermost(of: [inner, outer], holding: SourcePosition(line: 3, column: 5))
        let tied = USRJoin.innermost(of: [first, second], holding: SourcePosition(line: 2, column: 1))

        #expect(sharingEnd?.range == endTwin.range)
        #expect(innerFirst?.range == inner.range)
        #expect(tied?.key == "Lib::func a()")
    }

    @Test("""
        a unit naming one record files it under the unit's main file, a unit naming several files each under its \
        own file, and a unit with no main file files its record under the record's file
        """)
    func filing() {
        let occurrences = (1...4).map { Self.method("s:f\($0)", at: (line: $0, column: 1)) }
        let snapshot = Self.snapshot(
            units: [
                ("Sources/Lib/Main.swift", ["R1"]),
                ("Sources/Lib/Pair.swift", ["R2", "R3"]),
                ("", ["R4"])
            ],
            records: [
                IndexSnapshot.Record(name: "R1", path: "Sources/Lib/Other.swift", occurrences: [occurrences[0]]),
                IndexSnapshot.Record(name: "R2", path: "Sources/Lib/Two.swift", occurrences: [occurrences[1]]),
                IndexSnapshot.Record(name: "R3", path: "Sources/Lib/Three.swift", occurrences: [occurrences[2]]),
                IndexSnapshot.Record(name: "R4", path: "Sources/Lib/Four.swift", occurrences: [occurrences[3]])
            ]
        )

        let filed = USRJoin.occurrences(in: snapshot)

        #expect(filed == [
            "Sources/Lib/Main.swift": [occurrences[0]],
            "Sources/Lib/Two.swift": [occurrences[1]],
            "Sources/Lib/Three.swift": [occurrences[2]],
            "Sources/Lib/Four.swift": [occurrences[3]]
        ])
    }

    @Test("a record's primary definition is its USR's earliest in source order, whatever order the index lists them in")
    func earliestDefinition() {
        let key = "Lib::func f()"
        let places = [(line: 3, column: 5), (line: 2, column: 6), (line: 5, column: 5)]
        let snapshot = Self.snapshot(places.map { Self.method("s:f", at: $0) })

        let join = USRJoin(
            snapshot: snapshot,
            records: [Self.function(key, Self.span((2, 1), (8, 2)))],
            files: [Self.file],
            changedFiles: []
        )

        #expect(join.primary == [key: "s:f"])
        #expect(join.primaryDefinitions[key]?.position == SourcePosition(line: 2, column: 6))
        #expect(join.joinedCount == 3)
    }

    @Test("""
        a definition the innermost record isn't compatible with, and that is no subscript's getter, is listed with \
        that record's key as an incompatible kind
        """)
    func incompatibleDefinition() {
        let key = "Lib::func make()"
        let constructor = Self.definition(
            "s:init",
            at: (line: 3, column: 5),
            kind: IndexSymbolKind.constructor,
            subkind: IndexSymbolKind.Subkind.plain,
            relations: []
        )

        let join = USRJoin(
            snapshot: Self.snapshot([constructor]),
            records: [Self.function(key, Self.span((2, 1), (6, 2)))],
            files: [Self.file],
            changedFiles: []
        )

        #expect(Self.shown(join.withoutRecord) == ["noRecord s:init \(key) incompatibleKind"])
        #expect(join.primary.isEmpty)
    }

    @Test("""
        records of two USRs each, which no other record holds, keep none and are in disagreement, listed by key, \
        then USR
        """)
    func severalUSRs() {
        let names = (0..<Self.severalRecords).map { $0 < 10 ? "f0\($0)" : "f\($0)" }
        let keys = names.map { "Lib::func \($0)()" }
        let firstLines = keys.indices.map { Self.recordLines * $0 + 1 }
        let records = keys.indices.map { index in
            Self.function(keys[index], Self.span((firstLines[index], 1), (firstLines[index] + 2, 2)))
        }
        let later = keys.indices.map { Self.method("s:\(names[$0])b", at: (line: firstLines[$0] + 1, column: 6)) }
        let earlier = keys.indices.map { Self.method("s:\(names[$0])a", at: (line: firstLines[$0], column: 6)) }

        let join = USRJoin(
            snapshot: Self.snapshot(later + earlier),
            records: records,
            files: [Self.file],
            changedFiles: []
        )

        #expect(join.primary.isEmpty)
        #expect(join.inDisagreement == Set(keys))
        #expect(Self.shown(join.disagreements) == keys.indices.flatMap { index in
            ["a", "b"].map { "severalUSRs s:\(names[index])\($0) \(keys[index]) -" }
        })
    }
}
