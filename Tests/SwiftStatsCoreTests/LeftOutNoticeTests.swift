@testable import SwiftStatsCore
import Testing

/// What `scan` and the report say about the local packages a scan left out
/// (PRD §7.14, issue 178).
@Suite("Notice of packages left out of a scan")
struct LeftOutNoticeTests {
    /// What the report says of a package of unknown size.
    private let unread = "SwiftPM couldn't read a package of unknown size: its folder may be missing or empty, as when "
        + "a submodule isn't checked out."

    @Test("scan and the report name them with their size and the scan's own; without any, neither says a word")
    func wording() throws {
        var layout = try LeftOutLayout()
        defer { layout.remove() }
        try layout.add("root", lines: 2, dependingOn: [])
        #expect(LeftOutNotice.lines(for: try layout.scan(), isStored: true).isEmpty)
        #expect(LeftOutNotice.markdown(for: try layout.scan()).isEmpty)

        let report = try layout.scan().leavingOut([
            LeftOutPackage(name: "Small", path: "P/Small", files: 1, lines: 10, testFiles: 0),
            LeftOutPackage(name: "Lost", path: "P/Lost", files: nil, lines: nil, testFiles: nil),
            LeftOutPackage(name: "Big", path: "P/Big", files: 4, lines: 90, testFiles: 2)
        ])
        let named = "3 local packages in this folder that root depends on (5 source files, 100 lines, and 1 of "
            + "unknown size)"
        #expect(LeftOutNotice.lines(for: report, isStored: true) == [
            "Not scanned: \(named). This scan covers 1 source file, 2 lines. The report lists what it leaves out."
        ])
        #expect(LeftOutNotice.markdown(for: report) == [
            "",
            "**Not in this report:** \(named). The report covers 1 source file, 2 lines. Lines include blank lines "
                + "and comments. Each package of known size can be scanned by itself, but then without coverage from "
                + "this package's tests. \(unread)",
            "",
            "| Package | Folder | Source files | Lines | Test files |",
            "| --- | --- | --- | --- | --- |",
            "| Big | P/Big | 4 | 90 | 2 |",
            "| Small | P/Small | 1 | 10 | 0 |",
            "| Lost | P/Lost | — | — | — |"
        ])
    }

    @Test("one of unknown size isn't said to be scannable, and a scan that isn't stored points to its JSON")
    func exceptions() throws {
        var layout = try LeftOutLayout()
        defer { layout.remove() }
        try layout.add("root", lines: 2, dependingOn: [])
        let lost = try layout.scan().leavingOut([
            LeftOutPackage(name: "Lost", path: "Lost", files: nil, lines: nil, testFiles: nil)
        ])
        let kept = lost.leavingOut([LeftOutLayout.record("Kit", lines: 1)])

        #expect(LeftOutNotice.lines(for: lost, isStored: false) == [
            "Not scanned: 1 local package in this folder that root depends on (size unknown). This scan covers "
                + "1 source file, 2 lines. The JSON lists them in leftOutPackages."
        ])
        #expect(LeftOutNotice.markdown(for: lost)[1].hasSuffix("Lines include blank lines and comments. " + unread))
        #expect(LeftOutNotice.markdown(for: kept)[1].hasSuffix(
            "Each package can be scanned by itself, but then without coverage from this package's tests."
        ))
    }
}
