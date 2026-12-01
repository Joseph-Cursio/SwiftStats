@testable import SwiftStatsCore
import Testing

/// Where `FindingMapper` attaches a finding's place (PRD §7.16), on
/// records and types given directly: the innermost function record whose
/// lines hold the place's line, else the innermost type, else the file.
/// Records or types of one range resolve by the least key or name, as
/// `PositionPlacement` resolves them, so the order the scan lists them in
/// changes nothing (design B26). A type is named by `TypeOwner`, a local
/// one never with its file. Top-level code holds only its own statement
/// lines: a type declared between them takes its lines.
@Suite("Finding mapper")
struct FindingMapperTests {
    /// The file every record and type lies in.
    static let file = "Sources/Lib/Twins.swift"

    /// A production function record of `file` keyed `key`, over `range`.
    static func record(_ key: String, range: SourceSpan) -> FunctionRecord {
        record(key, range: range, kind: .function)
    }

    /// A production record of `file` of `kind` keyed `key`, over `range`.
    static func record(_ key: String, range: SourceSpan, kind: FunctionKind) -> FunctionRecord {
        FunctionRecord(
            key: key,
            module: "Lib",
            kind: kind,
            name: "twin",
            accessorKind: nil,
            file: file,
            range: range,
            strippedLines: range.end.line - range.start.line + 1,
            bodyLines: 1,
            parameterCount: 0,
            isDocumented: false,
            isAsync: false,
            bodyHash: "0a0a0a0a0a0a0a0a",
            parentKey: nil,
            ifConfig: nil,
            role: .production,
            access: .internal
        )
    }

    /// A struct of `file` named `name`, over `range`.
    static func type(_ name: String, range: SourceSpan) -> TypeRecord {
        TypeRecord(
            module: "Lib",
            kind: .structType,
            name: name,
            file: file,
            range: range,
            strippedLines: range.end.line - range.start.line + 1,
            memberCount: 1,
            isLocal: false,
            ifConfig: nil,
            conformances: []
        )
    }

    /// A span from `start` to `end`, each a line and a column.
    static func span(_ start: (Int, Int), _ end: (Int, Int)) -> SourceSpan {
        SourceSpan(
            start: SourcePosition(line: start.0, column: start.1),
            end: SourcePosition(line: end.0, column: end.1)
        )
    }

    @Test("B26: records of one range, and types of one range, attach by the least key or name in either order")
    func equalSpansResolveByKey() {
        let records = [
            Self.record("Lib::func beta()", range: Self.span((3, 5), (5, 6))),
            Self.record("Lib::func alpha()", range: Self.span((3, 5), (5, 6)))
        ]
        let types = [
            Self.type("Beta", range: Self.span((1, 1), (7, 2))),
            Self.type("Alpha", range: Self.span((1, 1), (7, 2)))
        ]

        for (listed, typesListed) in [(records, types), (Array(records.reversed()), Array(types.reversed()))] {
            let mapper = FindingMapper(
                records: listed,
                types: typesListed,
                files: [Self.file],
                topLevelLines: [:],
                fileScopedTypes: [:]
            )
            let inRecord = mapper.location(for: RawFinding.Place(file: Self.file, line: 4, column: 9))
            let inType = mapper.location(for: RawFinding.Place(file: Self.file, line: 2, column: 5))

            #expect(inRecord.attachedTo == .function)
            #expect(inRecord.owner == "Lib::func alpha()")
            #expect(inType.attachedTo == .type)
            #expect(inType.owner == "Lib::Alpha")
        }
    }

    @Test("""
        a place in a type declared between top-level statements attaches to the type; a place on a statement line \
        attaches to the top-level code
        """)
    func typeAmongTopLevelCode() {
        let mapper = FindingMapper(
            records: [Self.record("Lib::<top-level code>", range: Self.span((1, 1), (9, 10)), kind: .topLevelCode)],
            types: [Self.type("Shape", range: Self.span((4, 1), (6, 2)))],
            files: [Self.file],
            topLevelLines: [Self.file: [1, 2, 8, 9]],
            fileScopedTypes: [:]
        )

        let inType = mapper.location(for: RawFinding.Place(file: Self.file, line: 5, column: 5))
        let onStatement = mapper.location(for: RawFinding.Place(file: Self.file, line: 2, column: 1))

        #expect(inType.attachedTo == .type)
        #expect(inType.owner == "Lib::Shape")
        #expect(onStatement.attachedTo == .function)
        #expect(onStatement.owner == "Lib::<top-level code>")
    }

    @Test("""
        a local type is named without its file, though its file declares a file-scoped type of its name, as a \
        function's frame leaves a local type's name bare
        """)
    func localTypeOwner() {
        let book = TypeRecord(
            module: "Lib",
            kind: .structType,
            name: "Book",
            file: Self.file,
            range: Self.span((3, 5), (5, 6)),
            strippedLines: 3,
            memberCount: 1,
            isLocal: true,
            ifConfig: nil,
            conformances: []
        )

        #expect(TypeOwner.of(book, fileScopedTypes: ["Book"]) == "Lib::Book")
    }
}
