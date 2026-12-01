import Foundation
@testable import SwiftStatsCore
import Testing

/// Examples of the build output reader's properties past design D9's two or
/// three per property, moved out of `BuildOutputPBT` so each keeps running
/// outside the property suites: P1.5's diagnostics printed twice in one
/// file, a case its random runs leave to an example, and P1.6's byte order
/// mark kept first, the only test that shows the reader's guard. Each calls
/// its property's shared check.
@Suite("Build output reader: more examples")
struct BuildOutputExampleTests {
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
