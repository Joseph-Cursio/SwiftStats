@testable import SwiftStatsCore
import Testing

@Suite("KeyCollisions")
struct KeyCollisionsTests {
    private static func record(
        _ key: String,
        file: String,
        lines: ClosedRange<Int>,
        parent: String?
    ) -> FunctionRecord {
        let start = SourcePosition(line: lines.lowerBound, column: 1)
        return record(key, file: file, start: start, endLine: lines.upperBound, parent: parent)
    }

    private static func record(
        _ key: String,
        file: String,
        start: SourcePosition,
        endLine: Int,
        parent: String?
    ) -> FunctionRecord {
        FunctionRecord(
            key: key,
            module: "Lib",
            kind: .function,
            name: "f",
            accessorKind: nil,
            file: file,
            range: SourceSpan(start: start, end: SourcePosition(line: endLine, column: 1)),
            strippedLines: 1,
            bodyLines: 1,
            parameterCount: 0,
            isDocumented: false,
            isAsync: false,
            bodyHash: "0",
            parentKey: parent,
            ifConfig: nil,
            role: .production,
            access: .internal
        )
    }

    @Test("unique keys pass through untouched")
    func uniqueKeys() {
        let records = [Self.record("Lib::func a()", file: "A.swift", lines: 1...1, parent: nil)]
        let (resolved, warnings) = KeyCollisions.resolve(records)

        #expect(resolved == records)
        #expect(warnings.isEmpty)
    }

    @Test("colliding keys get the file, then the line")
    func fileThenLine() {
        let records = [
            Self.record("Lib::func a()", file: "A.swift", lines: 1...1, parent: nil),
            Self.record("Lib::func a()", file: "B.swift", lines: 1...1, parent: nil),
            Self.record("Lib::func a()", file: "B.swift", lines: 5...5, parent: nil)
        ]
        let (resolved, warnings) = KeyCollisions.resolve(records)

        #expect(resolved.map(\.key) == [
            "Lib::func a() @ A.swift",
            "Lib::func a() @ B.swift:1",
            "Lib::func a() @ B.swift:5"
        ])
        #expect(warnings.count == 1)
    }

    @Test("colliding parents in one file keep their own children, whose keys follow")
    func childrenFollowTheirOwnParent() {
        let records = [
            Self.record("Lib::func outer()", file: "A.swift", lines: 2...5, parent: nil),
            Self.record("Lib::func outer() / func inner()", file: "A.swift", lines: 3...3, parent: "Lib::func outer()"),
            Self.record("Lib::func outer()", file: "A.swift", lines: 8...11, parent: nil),
            Self.record("Lib::func outer() / func inner()", file: "A.swift", lines: 9...9, parent: "Lib::func outer()")
        ]
        let (resolved, _) = KeyCollisions.resolve(records)

        #expect(resolved.map(\.key) == [
            "Lib::func outer() @ A.swift:2",
            "Lib::func outer() @ A.swift:2 / func inner()",
            "Lib::func outer() @ A.swift:8",
            "Lib::func outer() @ A.swift:8 / func inner()"
        ])
        #expect(resolved[1].parentKey == "Lib::func outer() @ A.swift:2")
        #expect(resolved[3].parentKey == "Lib::func outer() @ A.swift:8")
    }

    @Test("collisions on one line are told apart by column")
    func sameLine() {
        let first = SourcePosition(line: 1, column: 10)
        let second = SourcePosition(line: 1, column: 40)
        let records = [
            Self.record("Lib::func run()", file: "A.swift", start: first, endLine: 1, parent: nil),
            Self.record("Lib::func run()", file: "A.swift", start: second, endLine: 1, parent: nil)
        ]
        let keys = KeyCollisions.resolve(records).records.map(\.key)

        #expect(keys == ["Lib::func run() @ A.swift:1:10", "Lib::func run() @ A.swift:1:40"])
    }

    /// B11: under a file-scoped parent the key already holds ` @ <file>`, so
    /// a collision among its children appends only the location, at the end
    /// of the child's key, before any grandchild's segment. The stored keys
    /// keep that place; the matching form drops the location there too.
    @Test("B11: children of a file-scoped parent collide to keys whose matching form drops the location")
    func fileScopedChildren() {
        let parent = "Lib::func outer() @ A.swift"
        let child = parent + " / func help()"
        let records = [
            Self.record(parent, file: "A.swift", lines: 1...12, parent: nil),
            Self.record(child, file: "A.swift", lines: 2...5, parent: parent),
            Self.record(child + " / func deep()", file: "A.swift", lines: 3...4, parent: child),
            Self.record(child, file: "A.swift", start: SourcePosition(line: 7, column: 5), endLine: 7, parent: parent),
            Self.record(child, file: "A.swift", start: SourcePosition(line: 7, column: 30), endLine: 7, parent: parent)
        ]
        let (resolved, warnings) = KeyCollisions.resolve(records)

        #expect(resolved.map(\.key) == [
            parent,
            child + ":2",
            child + ":2 / func deep()",
            child + ":7:5",
            child + ":7:30"
        ])
        #expect(resolved[2].parentKey == child + ":2")
        #expect(warnings.map(\.message) == [KeyCollisions.warningLead + child])
        #expect(resolved.map { KeyForm.withoutFile($0.key, file: "A.swift") } == [
            "Lib::func outer()",
            "Lib::func outer() / func help()",
            "Lib::func outer() / func help() / func deep()",
            "Lib::func outer() / func help()",
            "Lib::func outer() / func help()"
        ])
    }

    @Test("a key only shared across files, and the keys nested under it, can be read as its file alone gives them")
    func keysInFile() {
        let (outer, inner) = ("Lib::func outer()", "Lib::func outer() / func inner()")
        let records = [
            Self.record(outer, file: "A.swift", lines: 1...5, parent: nil),
            Self.record(inner, file: "A.swift", lines: 2...4, parent: outer),
            Self.record("Lib::func own()", file: "A.swift", lines: 7...7, parent: nil),
            Self.record(outer, file: "B.swift", lines: 1...1, parent: nil),
            Self.record(outer, file: "B.swift", lines: 3...3, parent: nil)
        ]
        let resolved = KeyCollisions.resolve(records).records
        let keys = KeyCollisions.keysInFile(of: records, resolved: resolved)

        // B.swift holds the key twice, so its two keep their locations alone too.
        #expect(keys == [
            "Lib::func outer() @ A.swift": outer,
            "Lib::func outer() @ A.swift / func inner()": inner
        ])
        let families = FunctionFamily.families(resolved.map { FunctionRow($0, snapshotId: 0) })
        let family = families.first { $0.id == "Lib::func outer() @ A.swift" }?.replacingKeys(keys)
        #expect(family?.id == outer)
        #expect(family?.root?.key == outer)
        #expect(family?.members.map(\.key) == [outer, inner])
        #expect(family?.members.map(\.parentKey) == [nil, outer])
    }
}
