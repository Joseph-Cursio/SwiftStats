//
//  FunctionIdentityExampleTests+Rounds.swift
//  SwiftStatsCoreTests
//
//  Where P4.7's law stops: `KeyCollisions.resolve` renames for at most
//  four rounds (`maximumRounds`), and `RecordGen` draws distinct starts and
//  plain keys so the property never meets the limit. Two pinned examples
//  of today's behaviour at it: keys that already look suffixed need a fifth
//  round, and members at one file, line and column get identical suffixes
//  every round; either way resolving gives up with a key still shared,
//  warning of each round's key, and `diff` leaves such a key to its later
//  rules with a warning (PRD §6.6 rule 1), where identical bodies match
//  nothing. Moved out of `FunctionIdentityPBT`, past design D9's examples
//  of P4.7, so they keep running outside the property suites.
//

@testable import SwiftStatsCore
import Testing

/// P4.7's limit: where resolving key collisions gives up.
extension FunctionIdentityExampleTests {
    /// A record of module `Lib` whose key is `key`, in `file`, starting at
    /// `line` and `column` and ending on the same line.
    static func collisionRecord(_ key: String, file: String, line: Int, column: Int) -> FunctionRecord {
        let start = SourcePosition(line: line, column: column)
        return FunctionRecord(
            key: key,
            module: RecordGen.module,
            kind: .function,
            name: "f",
            accessorKind: nil,
            file: file,
            range: SourceSpan(start: start, end: SourcePosition(line: line, column: column + RecordGen.width)),
            strippedLines: 1,
            bodyLines: RecordGen.bodyLines(of: 0),
            parameterCount: 0,
            isDocumented: false,
            isAsync: false,
            bodyHash: RecordGen.bodyHash(of: 0),
            parentKey: nil,
            ifConfig: nil,
            role: .production,
            access: key.contains(RecordGen.fileMarker) ? .private : .internal
        )
    }

    @Test("keys that look suffixed need a fifth round, so resolving gives up after four with a key still shared")
    func givesUpAfterFourRounds() {
        let shelf = "Sources/Lib/Shelf.swift"
        let base = "Lib::func f()"
        let records = [
            Self.collisionRecord(base, file: shelf, line: 2, column: 1),
            Self.collisionRecord(base, file: "Sources/Lib/Store.swift", line: 2, column: 1),
            Self.collisionRecord(base + " @ " + shelf, file: shelf, line: 2, column: 15),
            Self.collisionRecord(base + " @ " + shelf + ":2:1", file: shelf, line: 2, column: 29),
            Self.collisionRecord(base + " @ " + shelf + ":2:1:2:1", file: shelf, line: 2, column: 43),
            Self.collisionRecord(base + " @ " + shelf + ":2:1:2:1:2:1", file: shelf, line: 2, column: 57)
        ]
        let (keys, warnings) = KeyCollisions.resolve(records)
        let file = base + " @ " + shelf

        #expect(keys.map(\.key) == [
            file + ":2:1:2:1:2:1",
            base + " @ Sources/Lib/Store.swift",
            file + ":2:15",
            file + ":2:1:2:29",
            file + ":2:1:2:1:2:43",
            file + ":2:1:2:1:2:1"
        ])
        let warned = [base, file, file + ":2:1", file + ":2:1:2:1"]
        #expect(warnings.map(\.message) == warned.map { KeyCollisions.warningLead + $0 })
    }

    @Test("members at one file, line and column get identical suffixes every round, so their key stays shared")
    func identicalPlacesStayShared() {
        let shelf = "Sources/Lib/Shelf.swift"
        let records = [
            Self.collisionRecord("Lib::func run()", file: shelf, line: 3, column: 1),
            Self.collisionRecord("Lib::func run()", file: shelf, line: 3, column: 1)
        ]
        let (resolved, warnings) = KeyCollisions.resolve(records)
        let file = "Lib::func run() @ " + shelf

        #expect(resolved.map(\.key) == [file + ":3:1:3:1:3:1:3:1", file + ":3:1:3:1:3:1:3:1"])
        let warned = ["Lib::func run()", file + ":3:1", file + ":3:1:3:1", file + ":3:1:3:1:3:1"]
        #expect(warnings.map(\.message) == warned.map { KeyCollisions.warningLead + $0 })
    }
}
