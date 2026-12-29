import Foundation
@testable import SwiftStatsCore
import Testing

/// What `scan` prints on standard error about the settings of
/// `.swiftstats.yml` that do nothing (`UnusedKeyNotice`, PRD §10.1, issue
/// 206): a line for each, naming the file, and none for the scan's other
/// warnings.
@Suite("Notice of settings that do nothing")
struct UnusedKeyNoticeTests {
    /// The scan report of a package whose `.swiftstats.yml` is
    /// `configuration`, with no tools on PATH. Its two types named `Row`
    /// give the scan a warning about something else.
    private static func report(configuration: String) throws -> ScanReport {
        let package = try TemporaryPackage([
            "Sources/Lib/A.swift": "struct Row: View {}\n",
            "Sources/Lib/B.swift": "struct Row: Codable {}\n",
            ".swiftstats.yml": configuration
        ])
        defer { package.remove() }
        return try package.scan(tools: .nowhere)
    }

    @Test("a misspelt collector's name and options not read yet each get a line, and other warnings none")
    func unusedSettings() throws {
        let report = try Self.report(configuration: """
        collectors:
          swiftlint:
            options: [--strict]
          swift-lint:
            enabled: false
        """)

        #expect(report.warnings.count == 3)
        #expect(UnusedKeyNotice.lines(for: report) == [
            "Warning: .swiftstats.yml: `collectors.swift-lint` is accepted but not used yet; it has no effect on this "
                + "scan",
            "Warning: .swiftstats.yml: `collectors.swiftlint.options` is accepted but not used yet; it has no effect "
                + "on this scan"
        ])
    }

    @Test("settings that are read get no line, nor does a name with no settings")
    func usedSettings() throws {
        let report = try Self.report(configuration: """
        collectors:
          swiftlint:
            enabled: false
          swift-lint:
        """)

        #expect(report.warnings.count == 1)
        #expect(UnusedKeyNotice.lines(for: report).isEmpty)
    }
}
