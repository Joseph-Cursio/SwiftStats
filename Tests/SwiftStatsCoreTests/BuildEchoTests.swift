import Foundation
@testable import SwiftStatsCore
import Testing

/// A diagnostic's message read by the picture after it, which repeats the
/// whole of it: whatever source it quotes, it ends where the lines after its
/// first stop being those after the picture's repeat of its first. The
/// samples follow what Swift 6.4.4 prints, 6.3.3 and 6.4.0 alike.
@Suite("Build output: a message its picture repeats")
struct BuildEchoTests {
    /// The file the samples are in.
    static let file = "/work/Pkg/Tests/T/T.swift"

    /// What a standard error of `lines` gives.
    private static func output(_ lines: [String]) -> BuildOutput {
        BuildOutputReader.read(stderr: Data(lines.map { $0 + "\n" }.joined().utf8), log: Data())
    }

    /// What the compiler prints of a warning whose message is `message`, as
    /// lines: the warning, then its picture.
    private static func warning(_ message: [String]) -> [String] {
        ["\(file):4:22: warning: " + message[0]] + message.dropFirst()
            + ["3 | {", "4 |     _ = try #require(Till(", "  |                      `- warning: " + message[0]]
            + message.dropFirst() + ["5 | }", ""]
    }

    @Test("a message ends with its ID, whatever lines it quotes", arguments: [
        ["| a table |", "| b table |"],
        ["        || done"],
        ["        let coins = [penny]", "", "        return coins"],
        ["        let coins = [penny]", "            || done", "        return coins"],
        ["        let coins = [penny]"] + (1...25).map { "        // \($0)" },
        ["12 | let a = 1", "", "x [old]", "13 | let b = 1 [old]", "+--- box"],
        ["/a/b.swift:1:2: warning: fake one [fake_id]", " 1 | fake", "warning: other", "`- note: thing"],
        ["1.23ms\t/a/b.swift:1:2", "info: done"],
        ["  | `- warning: '#require(_:_:)' is redundant because 'Till(\"\"\"", "1 | a"],
        Array(repeating: "| [one]", count: 300)
    ])
    func quoted(lines: [String]) {
        let message = ["'#require(_:_:)' is redundant because 'Till(\"\"\""] + lines
            + ["\"\"\")' never equals 'nil' (from macro 'require')"]
        let printed = message.dropLast() + [(message.last ?? "") + " [bridged_warning]"]
        let read = Self.output(
            Self.warning(Array(printed)) + ["\(Self.file):9:1: warning: never used [pbd_never_used]"]
        )
        #expect(read.diagnostics.map(\.message) == [message.joined(separator: "\n"), "never used"])
        #expect(read.diagnostics.map(\.identifier) == ["bridged_warning", "pbd_never_used"])
        #expect(read.unparsedTimingLines == 0)
        #expect(read.otherWarningLines == 0)
        #expect(read.entries.isEmpty)
    }

    @Test("a message printed without an ID, as in a plugin target, is read whole too")
    func withoutIdentifier() {
        let read = Self.output(Self.warning(["'old()' is deprecated: first [one]", "", "| second |", "last"]))
        #expect(read.diagnostics.map(\.message) == ["'old()' is deprecated: first [one]\n\n| second |\nlast"])
        #expect(read.diagnostics.first?.identifier == nil)
    }

    @Test("a message in a macro's expansion ends at its origin note")
    func macroExpansion() throws {
        let message = ["'gone()' is deprecated: first [two]", "| third |", "", " 4 | row [availability_deprecated]"]
        let read = Self.output(
            ["macro expansion #expect:1:20: warning: " + message[0]] + message.dropFirst() + [
                "`- \(Self.file):86:26: note: expanded code originates here",
                "86 |     #expect(gone() == 1)",
                "   +--- macro expansion #expect ---",
                "   |1 | Testing.__check(gone() == 1)",
                "   |  |                 `- warning: " + message[0]
            ] + message.dropFirst() + ["   +----------------", "87 | }", ""]
        )
        let found = try #require(read.diagnostics.first)
        #expect(read.diagnostics.count == 1)
        #expect(found.identifier == "availability_deprecated")
        #expect(found.message == "'gone()' is deprecated: first [two]\n| third |\n\n 4 | row")
        #expect(found.origin == BuildPlace(path: Self.file, line: 86, column: 26))
    }

    @Test("a picture that repeats the message past the lines looked through doesn't count", arguments: [
        (900, 901), (1_100, 1)
    ])
    func limit(quoted: Int, lines: Int) {
        let read = Self.output(
            Self.warning(["'gone()' is deprecated: first"] + Array(repeating: "| row", count: quoted))
        )
        #expect(read.diagnostics.map { $0.message.split(separator: "\n").count } == [lines])
    }

    @Test("a warning with no picture of its own isn't read by the picture of the same one further down")
    func anothersPicture() {
        let message = ["'gone()' is deprecated: first", "last [availability_deprecated]"]
        let read = Self.output(["\(Self.file):1:1: warning: " + message[0], "more", ""] + Self.warning(message))
        #expect(read.diagnostics.map(\.message) == [
            "'gone()' is deprecated: first\nmore", "'gone()' is deprecated: first\nlast"
        ])
    }
}
