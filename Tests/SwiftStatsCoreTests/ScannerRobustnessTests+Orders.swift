//
//  ScannerRobustnessTests+Orders.swift
//  SwiftStatsCoreTests
//
//  The orders a scan lists things in where the order of collection
//  differs: types and records by file path though targets are collected
//  by name, findings at one place by tool, rule and message, warnings by
//  file and then message, and Sitrep's files by path, which decides the
//  longest file among files as long. Each order is checked from more than
//  one listing, since a sort that kept its input would pass from one.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The scan's orders.
extension ScannerRobustnessTests {
    /// The line every finding in the order examples is on.
    private static let findingLine = 3
    /// The column every finding in the order examples is at.
    private static let findingColumn = 5

    /// A finding of `tool`, `rule` and `message` at `findingLine` and
    /// `findingColumn` of `Sources/Lib/A.swift`, attached to the file.
    private static func finding(_ tool: String, _ rule: String, _ message: String) -> Finding {
        Finding(
            tool: tool,
            rule: rule,
            category: nil,
            kind: .defect,
            severity: "warning",
            message: message,
            symbol: nil,
            locations: [
                FindingLocation(
                    file: "Sources/Lib/A.swift",
                    line: findingLine,
                    column: findingColumn,
                    attachedTo: .file,
                    owner: nil
                )
            ]
        )
    }

    /// A finding's tool, rule and message.
    private static func named(_ finding: Finding) -> String {
        "\(finding.tool) \(finding.rule) \(finding.message)"
    }

    @Test("a test target named before a production target lists its types and records after it, by path")
    func typesAcrossTargetsByPath() throws {
        // Targets are collected in name order, so AlphaTests comes first;
        // only the file clause puts it after Zed.
        let package = try TemporaryPackage(
            [
                "Sources/Zed/Z.swift": "struct Zed { func zed() { } }\n",
                "Tests/AlphaTests/A.swift": "struct Alpha { func alpha() { } }\n"
            ],
            targets: [
                DescribedTarget(
                    name: "Zed",
                    type: "library",
                    moduleType: "SwiftTarget",
                    path: "Sources/Zed",
                    sources: ["Z.swift"]
                ),
                DescribedTarget(
                    name: "AlphaTests",
                    type: "test",
                    moduleType: "SwiftTarget",
                    path: "Tests/AlphaTests",
                    sources: ["A.swift"]
                )
            ]
        )
        defer { package.remove() }

        let report = try package.scan(tools: .nowhere)

        #expect(report.types.map(\.file) == ["Sources/Zed/Z.swift", "Tests/AlphaTests/A.swift"])
        #expect(report.records.map(\.file) == ["Sources/Zed/Z.swift", "Tests/AlphaTests/A.swift"])
    }

    @Test("findings at one place sort by tool, then rule, then message, however they are listed")
    func findingsAtOnePlace() {
        let sorted = [
            Self.finding("swiftlint", "unused", "b"),
            Self.finding("swiftprojectlint", "a_rule", "a"),
            Self.finding("swiftprojectlint", "b_rule", "a"),
            Self.finding("swiftprojectlint", "b_rule", "b")
        ]
        let names = sorted.map(Self.named)

        #expect(sorted.sorted(by: PackageScanner.findingOrder).map(Self.named) == names)
        #expect(sorted.reversed().sorted(by: PackageScanner.findingOrder).map(Self.named) == names)
    }

    @Test("warnings sort by file, one with no file first, then by message, however they are listed")
    func warningsByFileThenMessage() {
        let sorted = [
            ScanWarning(file: nil, message: "b"),
            ScanWarning(file: "A.swift", message: "a"),
            ScanWarning(file: "A.swift", message: "b"),
            ScanWarning(file: "B.swift", message: "a")
        ]

        #expect(sorted.sorted(by: PackageScanner.warningOrder) == sorted)
        #expect(sorted.reversed().sorted(by: PackageScanner.warningOrder) == sorted)
    }

    @Test("of two files as long, Sitrep's longest file is the first in path order")
    func longestFileTieByPath() throws {
        let package = try TemporaryPackage([
            "Sources/Lib/A.swift": "struct A { }\n",
            "Sources/Lib/B.swift": "struct B { }\n"
        ])
        defer { package.remove() }

        let report = try package.scan(tools: .nowhere)

        #expect(report.sitrep.scanStats.longestFile?.name == "A.swift")
    }
}
