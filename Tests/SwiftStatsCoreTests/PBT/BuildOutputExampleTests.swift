import Foundation
@testable import SwiftStatsCore
import Testing

/// Examples of the build output reader's properties past design D9's two or
/// three per property, moved out of `BuildOutputPBT` so each keeps running
/// outside the property suites: P1.1's entries as read under the root,
/// outside it and on the package's file; P1.5's diagnostics printed twice
/// in one file, a case its random runs leave to an example, and a line
/// of the information separators, which isn't blank (design B9); and
/// P1.6's byte order mark kept first, the only test that shows the
/// reader's guard. Each calls its property's shared check.
@Suite("Build output reader: more examples")
struct BuildOutputExampleTests {
    @Test("""
        entries as read under the root in a file the package doesn't hold drop as unscanned and those outside it as \
        outside the root, each with its time rounded half up; one on the package's file goes to its record
        """)
    func asReadEntriesDropWhereTheyLie() throws {
        guard let library = try BuildOutputPBT.library() else {
            return
        }
        defer { library.package.remove() }
        let root = BuildOutputGen.recordedRoot
        let outside = BuildPlace(path: "/p/a.swift", line: 3, column: 4)
        let sample = BuildOutputPBT.output(
            [
                BuildOutputPBT.timing(
                    "1.25",
                    hundredths: 125,
                    place: BuildPlace(path: root + "/Sources/Lib/Other.swift", line: 1, column: 2)
                ),
                BuildOutputPBT.timing("2.50", hundredths: 250, place: outside),
                BuildOutputPBT.timing(
                    "0.75",
                    hundredths: 75,
                    place: BuildPlace(path: root + "/" + BuildOutputPBT.libraryFile, line: 1, column: 13)
                )
            ],
            log: []
        )
        let mapped = library.mapper.map(BuildOutputPBT.rooted(sample.entries, at: library.root))

        #expect(BuildOutputPBT.check(sample, library: library))
        #expect(mapped.dropped.unscanned == BuildEntryCount(entries: 1, milliseconds: 1))
        #expect(mapped.dropped.outsideRoot == BuildEntryCount(entries: 1, milliseconds: 3))
        #expect(mapped.records.map(\.key) == ["Lib::func first() -> Int"])
    }

    /// The decided-rules generator draws a diagnostic twice within one file
    /// in only 1 of 1,000 outputs (its meta-test), so P1.5's random runs
    /// leave this case to this example: a reader keeping diagnostics once
    /// only across the two files would almost always pass them.
    @Test("the recorded diagnostics printed twice in the standard error are each kept once")
    func repeatedDiagnosticsKeptOnce() {
        let sample = GeneratedBuildOutput(
            rules: .decided,
            stderr: BuildFileDraft(
                blocks: BuildOutputGen.recordedGroups + BuildOutputGen.recordedGroups,
                decorations: [],
                terminated: true
            ),
            log: BuildFileDraft(blocks: [], decorations: [], terminated: true)
        )
        let read = BuildOutputReader.read(stderr: sample.stderr, log: sample.log)

        #expect(BuildOutputPBT.checkDiagnostics(sample, read: read))
        #expect(read.diagnostics.map(\.identifier) == ["pound_warning", "no_throw_in_try", "bridged_warning"])
    }

    /// Design B9, pinned behaviour with no decision: a blank line's white
    /// space is Swift's `isWhitespace`, which leaves U+001C to U+001F out,
    /// though Python's `str.strip()` counts them. The checker follows
    /// Swift, and the differential's B9 entry explains only a checker
    /// that drifts back. So a message with no ID takes a line of the four
    /// and the ID after it, while a line of U+00A0 and U+3000, white space
    /// to Swift, ends a message, leaving the ID after it unread.
    @Test("""
        a line of U+001C to U+001F isn't blank, so a message with no ID takes it and the ID after it; a line of \
        other white space ends one (B9)
        """)
    func separatorLineNotBlank() {
        let separators = "\u{1C}\u{1D}\u{1E}\u{1F}"
        let place = BuildOutputInterpreterTests.place
        let identified = SuffixedText(body: "x", identifier: .valid("bridged_warning"), group: .absent)
        let taken = [
            BuildOutputInterpreterTests.header(SuffixedText("open"), location: .file(place), severity: .warning),
            BuildOutputInterpreterTests.plain(SuffixedText(separators)),
            BuildOutputInterpreterTests.plain(identified)
        ]
        let ended = [
            BuildOutputInterpreterTests.header(SuffixedText("shut"), location: .file(place), severity: .error),
            BuildLineDraft(.blank, text: "\u{A0}\u{3000}", traits: []),
            BuildOutputInterpreterTests.plain(identified)
        ]
        let sample = GeneratedBuildOutput(
            rules: .decided,
            stderr: BuildOutputInterpreterTests.file([taken, ended]),
            log: BuildOutputInterpreterTests.file([])
        )
        let read = BuildOutputReader.read(stderr: sample.stderr, log: sample.log)

        #expect(BuildOutputPBT.checkDiagnostics(sample, read: read))
        #expect(read.diagnostics.map(\.message) == ["open\n\(separators)\nx", "shut"])
        #expect(read.diagnostics.map(\.identifier) == ["bridged_warning", nil])
    }

    /// The generator's byte order marks start only lines whose reading
    /// they don't change (calibration: with the guard removed, P1.6 passed
    /// 20 of 20 runs), so this example is what shows the guard works.
    @Test("a warning starting with a byte order mark is wrapped after the mark, so it reads as before")
    func byteOrderMarkKeptFirst() {
        let text = "/p/a.swift:1:2: warning: x [bridged_warning]"
        let header = BuildLineDraft(
            .header(
                location: .file(BuildPlace(path: "/p/a.swift", line: 1, column: 2)),
                severity: .warning,
                message: SuffixedText(body: "x", identifier: .valid("bridged_warning"), group: .absent)
            ),
            text: String(EscapeWrapGen.byteOrderMark) + text,
            traits: []
        )
        let wrapped = BuildOutputPBT.wrapped(
            [header],
            log: [],
            wraps: [BuildOutputPBT.wrap(.csi, 0, BuildOutputPBT.colourStep, joining: false)]
        )
        let original = BuildOutputReader.read(stderr: wrapped.plainStderr, log: wrapped.plainLog)
        let read = BuildOutputReader.read(stderr: wrapped.stderr, log: wrapped.log)

        #expect(wrapped.stderrLines.map(\.plain) == [Data((String(EscapeWrapGen.byteOrderMark) + text + "\n").utf8)])
        #expect(BuildOutputPBT.checkEscapes(wrapped, original: original, read: read))
        #expect(read.diagnostics.map(\.location) == [.file(BuildPlace(path: "/p/a.swift", line: 1, column: 2))])
    }
}
