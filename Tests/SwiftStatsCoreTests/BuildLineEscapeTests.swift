//
//  BuildLineEscapeTests.swift
//  SwiftStatsCoreTests
//
//  How an OSC sequence ends in a line of the T1 build's output (M7, design
//  §6.1), as xterm ends it (decided 2026-12-01): after its BEL or its
//  string terminator `ESC \`, taken out with it; cut off by an `ESC` that
//  doesn't start `ESC \`, just before that `ESC`, which starts the next
//  sequence; and cut off by the line's end, at that end. A backslash after
//  a BEL, and a BEL after a sequence has ended, are text. CAN and SUB, which
//  cancel an OSC in xterm, are taken out with it here instead (decided
//  2026-12-02).
//

@testable import SwiftStatsCore
import Testing

/// `BuildLineEscapes.strip` on OSC sequences, ended and cut off.
@Suite("Build line escapes")
struct BuildLineEscapeTests {
    @Test(
        """
        an OSC sequence ends after its BEL or its string terminator, taken out with it, and a backslash after the \
        BEL or a BEL after the terminator is text
        """,
        arguments: [
            (written: "a\u{1B}]8;;https://swift.org\u{07}b", read: "ab"),
            (written: "a\u{1B}]8;;https://swift.org\u{1B}\\b", read: "ab"),
            (written: "a\u{1B}]8;;https://swift.org\u{07}\\b", read: "a\\b"),
            (written: "a\u{1B}]8;;https://swift.org\u{1B}\\\u{07}b", read: "a\u{07}b")
        ]
    )
    func terminatedOSC(written: String, read: String) {
        let stripped = BuildLineEscapes.strip(written)
        #expect(Array(stripped.text.unicodeScalars) == Array(read.unicodeScalars))
        #expect(stripped.escaped)
    }

    @Test(
        """
        an OSC sequence cut off by an escape that starts no string terminator ends just before it, and that escape \
        starts the next sequence; one cut off by the line's end runs to it (as xterm reads them, decided 2026-12-01)
        """,
        arguments: [
            (written: "a\u{1B}]8;;https://swift.org", read: "a"),
            (written: "a\u{1B}]8;;https://swift.org\u{1B}", read: "a"),
            (written: "\u{1B}]8;;https://swift.org\u{1B}[31mred", read: "red"),
            (written: "\u{1B}]8;;https://swift.org\u{1B}7y", read: "y"),
            (written: "\u{1B}]8;;https://swift.org\u{1B}]8;;\u{07}link", read: "link")
        ]
    )
    func cutOffOSC(written: String, read: String) {
        let stripped = BuildLineEscapes.strip(written)
        #expect(Array(stripped.text.unicodeScalars) == Array(read.unicodeScalars))
        #expect(stripped.escaped)
    }

    @Test(
        """
        a CAN or SUB inside an OSC sequence is taken out with it and doesn't end it, unlike xterm
        """,
        arguments: ["\u{18}", "\u{1A}"]
    )
    func cancelInsideOSC(control: String) {
        let stripped = BuildLineEscapes.strip("a\u{1B}]8;;https://swift.org" + control + "b\u{07}c")

        #expect(Array(stripped.text.unicodeScalars) == Array("ac".unicodeScalars))
        #expect(stripped.escaped)
    }
}
