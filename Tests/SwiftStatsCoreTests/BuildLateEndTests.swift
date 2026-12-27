import Foundation
@testable import SwiftStatsCore
import Testing

/// A diagnostic's message read on for its ID, past a blank line or the 20
/// lines a message with none takes at most, as one that quotes such source
/// needs, when the picture the compiler prints comes directly after it, and
/// what ends it before one is found, when no picture repeats it
/// (`BuildEchoTests`). The samples follow what Swift 6.4.4
/// prints for a redundant `#require`.
@Suite("Build output: an ID far down a message")
struct BuildLateEndTests {
    /// The package root the samples are in.
    static let root = "/work/Pkg"

    /// The diagnostics of a standard error of `lines`.
    private static func diagnostics(_ lines: [String]) -> [BuildDiagnostic] {
        BuildOutputReader.read(stderr: Data(lines.map { $0 + "\n" }.joined().utf8), log: Data()).diagnostics
    }

    /// What the compiler prints of a `#require` whose call is written as
    /// `quoted`: the warning, then its picture, which repeats it.
    private static func redundantRequire(_ quoted: [String]) -> [String] {
        let call = ["'#require(_:_:)' is redundant because 'Coin("] + quoted.dropLast()
            + [(quoted.last ?? "") + ")' never equals 'nil' (from macro 'require') [bridged_warning]"]
        return ["\(root)/Tests/T/T.swift:4:22: warning: " + call[0]] + call.dropFirst()
            + ["4 |     _ = try #require(Coin(", "  |                      `- warning: " + call[0]] + call.dropFirst()
            + ["5 | }", ""]
    }

    @Test("a message that quotes blank lines or more than 20 lines ends at the line with its ID", arguments: [
        ["", "        1, 2"],
        ["        1,", "\t", "", "        2"],
        ["", "        \"/p/A.swift:1:1: warning: w\",", "        // The total: error: none", "        2"],
        (1...30).map { "        + \($0)" },
        (1...30).map { "        + \($0)" } + ["", "        2"]
    ])
    func lateIdentifier(quoted: [String]) {
        let found = Self.diagnostics(
            Self.redundantRequire(quoted) + ["\(Self.root)/A.swift:1:1: warning: never used [pbd_never_used]"]
        )
        #expect(found.map(\.identifier) == ["bridged_warning", "pbd_never_used"])
        #expect(found.first?.message == "'#require(_:_:)' is redundant because 'Coin(\n"
            + quoted.joined(separator: "\n") + ")' never equals 'nil' (from macro 'require')")
    }

    @Test("a message with no ID is cut at a blank line when something else is before the line with one", arguments: [
        "\(root)/A.swift:2:1: warning: another [some_id]",
        "\(root)/A.swift:2: warning: with no column [some_id]",
        "macro expansion #`a name`:1:1: error: another [some_id]",
        "macro expansion #expect:1:1: warning: another [some_id]",
        "1.00ms\t\(root)/A.swift:4:13",
        "1.234ms\t<invalid loc> [some_id]",
        "12 | let x = [some_id]",
        "   |     `- warning: another [some_id]",
        "`- \(root)/A.swift:4:13: note: expanded code originates here [some_id]",
        "+--- macro expansion #expect [some_id]",
        "[#NoUsage]: <https://docs.swift.org/compiler/documentation/diagnostics/no-usage>",
        "info: done [some_id]"
    ])
    func lateStops(stop: String) {
        let found = Self.diagnostics(
            ["\(Self.root)/A.swift:1:1: warning: open", "more", "", stop, "after it [other_id]"]
        )
        #expect(found.first?.message == "open\nmore")
        #expect(found.first?.identifier == nil)
    }

    @Test("the code pictured after a message that quotes a blank line is read")
    func excerptAfterBlank() throws {
        let message = ["result of call to 'sort(", "", "    2)' is unused [expression_unused_result_call]"]
        let found = Self.diagnostics(
            ["Shop/Till.swift:5:9: warning: " + message[0]] + message.dropFirst() + [
                "`- \(Self.root)/Till.swift:4:30: note: expanded code originates here",
                "4 |     var coins = 0 { didSet { count(); sort(2) } }",
                "  +--- macro expansion @ObservationTracked ---",
                "  | 5 |         sort(",
                "  |   |         `- warning: " + message[0]
            ] + message.dropFirst() + ["  | 6 |         count()", "  +-----------------", ""]
        )
        let excerpt = try #require(found.first?.excerpt)
        #expect(found.count == 1)
        #expect(excerpt.lines == ["        sort(", "        count()"])
        #expect(excerpt.index == 0)
    }

    @Test("a message with no ID keeps out a line past a blank one that ends with a word in brackets", arguments: [
        [],
        ["", "12 | let a = 1"],
        ["All done", "12 | let a = 1"],
        ["info: done"],
        ["1.00ms\t<invalid loc>"],
        ["[#NoUsage]: <https://docs.swift.org/compiler/documentation/diagnostics/no-usage>"],
        ["\(root)/A.swift:9:1: warning: another"]
    ])
    func unpicturedOutput(after: [String]) {
        let found = Self.diagnostics([
            "\(Self.root)/A.swift:3:1: warning: Line Length Violation: too long (line_length)", "",
            "Checked 1 file in Sources [ok]"
        ] + after)
        #expect(found.first?.message == "Line Length Violation: too long (line_length)")
        #expect(found.first?.identifier == nil)
    }

    @Test("a quoted line that ends with a word in brackets, a blank line after it, doesn't end the message")
    func bracketsBeforeBlank() {
        let quoted = ["make {", "", "    let all = [one]", "", "    return all", "}"]
        let found = Self.diagnostics(Self.redundantRequire(quoted))
        #expect(found.map(\.identifier) == ["bridged_warning"])
        #expect(found.first?.message == "'#require(_:_:)' is redundant because 'Coin(\n"
            + quoted.joined(separator: "\n") + ")' never equals 'nil' (from macro 'require')")
    }

    @Test("a quoted line that starts with | ends a message that no picture repeats", arguments: [
        "    || list == [two]", "| [one]", "    |- [one]", "+--- [one]"
    ])
    func quotedBar(line: String) {
        let found = Self.diagnostics(
            ["\(Self.root)/A.swift:1:1: warning: open", "", "    list == [one]", line, "end [some_id]", ""]
        )
        #expect(found.map(\.identifier) == [nil])
        #expect(found.first?.message == "open")
    }

    @Test("a numbered row or an origin note directly after the ID ends the message", arguments: [
        "12 | let a = 1",
        " 9 | ",
        "`- \(root)/A.swift:4:13: note: expanded code originates here"
    ])
    func pictureEnds(picture: String) {
        let found = Self.diagnostics([
            "\(Self.root)/A.swift:1:1: warning: open", "", "end [some_id]", picture, "", "a log line [word]", "13 | }"
        ])
        #expect(found.map(\.message) == ["open\n\nend"])
        #expect(found.first?.identifier == "some_id")
    }

    @Test("a message is read on for its ID as far as 200 lines after its first, and no further")
    func lateEndLimit() {
        let first = "\(Self.root)/A.swift:1:1: warning: open"
        let last = ["end [some_id]", "12 | let a = 1"]
        let within = Self.diagnostics([first] + Array(repeating: "more", count: 199) + last)
        let past = Self.diagnostics([first] + Array(repeating: "more", count: 200) + last)
        #expect(within.first?.identifier == "some_id")
        #expect(past.first?.identifier == nil)
        #expect(past.first?.message.split(separator: "\n").count == BuildOutputReader.continuationLimit + 1)
    }
}
