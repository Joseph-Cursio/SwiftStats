//
//  WarningReaderTests+Copies.swift
//  SwiftStatsCoreTests
//
//  Which of the build's warnings are copies of one another: those with one
//  place, one ID and one message, not those that only share the place and
//  the ID (issue 124).
//

@testable import SwiftStatsCore
import Testing

extension WarningReaderTests {
    @Test("copies of one warning at one place, with one ID and one message, collapse")
    func duplicates() throws {
        let plugged = try Self.plugged()
        defer { plugged.package.remove() }
        let file = plugged.root + "/Sources/Lib/Lib.swift"
        let read = plugged.reader(changedFiles: []).read([
            Self.warning(file, line: 2, column: 9, identifier: "pbd_never_used"),
            Self.warning(file, line: 2, column: 9, identifier: "pbd_never_used"),
            Self.warning(file, line: 2, column: 9, identifier: "other_id"),
            Self.warning(file, line: 2, column: 9, identifier: nil, message: "plain"),
            Self.warning(file, line: 2, column: 9, identifier: nil, message: "plain")
        ])
        #expect(read.findings.map(\.rule) == ["other_id", "pbd_never_used", "unidentified"])
    }

    @Test("warnings at one place with one ID and different messages are each a finding, by message (issue 124)")
    func differentMessages() throws {
        let plugged = try Self.plugged()
        defer { plugged.package.remove() }
        let file = plugged.root + "/Sources/Lib/Lib.swift"
        let messages = ["'Old' is deprecated: old type", "'init()' is deprecated: old init"]
        let read = plugged.reader(changedFiles: []).read((messages.reversed() + messages).map { message in
            Self.warning(file, line: 2, column: 9, identifier: "availability_deprecated", message: message)
        })
        #expect(read.findings.map(\.message) == messages)
        #expect(read.findings.allSatisfy { $0.rule == "availability_deprecated" })
        #expect(Self.identities(read.findings).count == 1)
    }

    @Test("a macro's warnings that share their origin and ID are each a finding, once per message (issue 124)")
    func macroMessages() throws {
        let plugged = try Self.plugged()
        defer { plugged.package.remove() }
        let origin = BuildPlace(path: plugged.root + "/Sources/Lib/Lib.swift", line: 2, column: 19)
        let read = plugged.reader(changedFiles: []).read([(1, "one"), (2, "two"), (3, "one")].map { line, message in
            BuildDiagnostic(
                severity: .warning,
                location: .macro(name: "#expect", line: line, column: 9),
                message: message,
                identifier: "bridged_warning",
                group: nil,
                origin: origin
            )
        })
        #expect(read.findings.map(\.message) == ["one", "two"])
        #expect(read.unmapped == 0)
    }
}
