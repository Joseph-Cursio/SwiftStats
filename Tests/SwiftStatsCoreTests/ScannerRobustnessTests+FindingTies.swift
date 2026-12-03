//
//  ScannerRobustnessTests+FindingTies.swift
//  SwiftStatsCoreTests
//
//  The report's findings in one order whatever order they come in
//  (decided 2026-12-02): findings alike in first place, tool, rule and
//  message sort by severity, kind, category and symbol, then by every
//  location in turn, every string by its UTF-8 bytes (decided
//  2026-12-03), so two spellings of one text sort apart. Each example
//  hands a scanned report the same findings in their sorted order and
//  reversed, or in every order, as a carried tool's findings are handed
//  to it, and expects one list from all; a sort that kept a tie in its
//  input order would give two. Two more take spellings of a text that
//  `String` compares neither less nor equal, which the bytes order: of
//  two such findings exactly one comes first, and three such findings,
//  differing in any one string the order reads, sort to one list from
//  every order.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The order of findings tied in first place, tool, rule and message.
extension ScannerRobustnessTests {
    /// The tool of every finding in the tie examples.
    private static let tieTool = "swiftlint"
    /// The file every tie example's first location is in.
    private static let tieFile = "Sources/Lib/A.swift"
    /// The line of every tie example's first location.
    private static let tieLine = 3
    /// The column of every tie example's first location.
    private static let tieColumn = 5

    /// A finding alike but for the fields given; by default of `tieTool`
    /// and rule `unused`, message `m`, a warning, a defect, with no
    /// category or symbol, at one location attached to its file.
    private static func tied(
        tool: String = tieTool,
        rule: String = "unused",
        message: String = "m",
        severity: String = "warning",
        kind: FindingKind = .defect,
        category: String? = nil,
        symbol: String? = nil,
        locations: [FindingLocation] = [place()]
    ) -> Finding {
        Finding(
            tool: tool,
            rule: rule,
            category: category,
            kind: kind,
            severity: severity,
            message: message,
            symbol: symbol,
            locations: locations
        )
    }

    /// A location in `file`, at `line` and `column`, attached to `target`
    /// with `owner`; by default the tie examples' first place, attached to
    /// its file.
    private static func place(
        _ file: String = tieFile,
        line: Int? = tieLine,
        column: Int? = tieColumn,
        target: FindingTarget = .file,
        owner: String? = nil
    ) -> FindingLocation {
        FindingLocation(file: file, line: line, column: column, attachedTo: target, owner: owner)
    }

    /// A scanned report of a one-file package with no tools, to hand
    /// findings to.
    private static func scannedReport() throws -> ScanReport {
        let package = try TemporaryPackage(["Sources/Lib/A.swift": "struct A { }\n"])
        defer { package.remove() }
        return try package.scan(tools: .nowhere)
    }

    /// Whether `forward` and `reversed`, what a report listed when handed
    /// `expected` in its order and reversed, are both `expected`, in its
    /// order. Records an issue for each that isn't.
    private static func checkTieOrder(_ expected: [Finding], forward: [Finding], reversed: [Finding]) -> Bool {
        #expect(forward == expected, "listed from the sorted order")
        #expect(reversed == expected, "listed from the reversed order")
        return forward == expected && reversed == expected
    }

    /// Whether `forward` and `reversed`, what a report listed when handed
    /// `expected` in its order and reversed, encode to `expected`'s bytes:
    /// `==` reads two spellings of one string as equal, so the JSON tells
    /// them apart. Records an issue for each that doesn't.
    private static func checkSpelledOrder(
        _ expected: [Finding],
        forward: [Finding],
        reversed: [Finding]
    ) throws -> Bool {
        let wanted = try encoded(expected)
        let fromForward = try encoded(forward)
        let fromReversed = try encoded(reversed)
        #expect(fromForward == wanted, "listed from the sorted order")
        #expect(fromReversed == wanted, "listed from the reversed order")
        return fromForward == wanted && fromReversed == wanted
    }

    /// Every order of `items`.
    private static func permutations(of items: [Int]) -> [[Int]] {
        guard items.count > 1 else {
            return [items]
        }
        return items.indices.flatMap { index in
            var rest = items
            let item = rest.remove(at: index)
            return permutations(of: rest).map { [item] + $0 }
        }
    }

    /// `findings` as sorted-key JSON, which tells two spellings of one
    /// string apart.
    private static func encoded(_ findings: [Finding]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(findings)
    }

    @Test("findings alike in first place, tool, rule and message sort by severity, kind, category and symbol")
    func tiesBySeverityKindCategoryAndSymbol() throws {
        let report = try Self.scannedReport()
        // Each finding comes after the one before it by one field, read
        // in the stated order: a missing category or symbol first.
        let expected = [
            Self.tied(severity: "error"),
            Self.tied(kind: .census, category: "z", symbol: "z"),
            Self.tied(),
            Self.tied(category: "a"),
            Self.tied(category: "a", symbol: "s")
        ]

        #expect(Self.checkTieOrder(
            expected,
            forward: report.with(findings: expected, of: Self.tieTool).findings,
            reversed: report.with(findings: expected.reversed(), of: Self.tieTool).findings
        ))
    }

    @Test("findings alike but for a location sort by every location in turn, a missing line or column first")
    func tiesByEveryLocation() throws {
        let report = try Self.scannedReport()
        let owned = Self.place(target: .function, owner: "Lib::g()")
        // The first place is the same throughout; what it attaches to, its
        // owner, then the locations after it decide.
        let expected = [
            Self.tied(),
            Self.tied(locations: [Self.place(target: .function, owner: "Lib::f()")]),
            Self.tied(locations: [owned]),
            Self.tied(locations: [owned, Self.place("Sources/Lib/B.swift", line: nil, column: nil)]),
            Self.tied(locations: [owned, Self.place("Sources/Lib/B.swift", line: 1, column: nil)]),
            Self.tied(locations: [owned, Self.place("Sources/Lib/B.swift", line: 1, column: 2)])
        ]

        #expect(Self.checkTieOrder(
            expected,
            forward: report.with(findings: expected, of: Self.tieTool).findings,
            reversed: report.with(findings: expected.reversed(), of: Self.tieTool).findings
        ))
    }

    @Test("a finding with no location, or no line or column at its first, sorts before one with them")
    func tiesWithMissingPlaces() throws {
        let report = try Self.scannedReport()
        // A missing first location, line or column reads as an empty file,
        // line 0 or column 0 in the first place, so these tie there.
        let expected = [
            Self.tied(locations: []),
            Self.tied(locations: [Self.place("", line: nil, column: nil)]),
            Self.tied(locations: [Self.place("", line: 0, column: nil)]),
            Self.tied(locations: [Self.place("", line: 0, column: 0)])
        ]

        #expect(Self.checkTieOrder(
            expected,
            forward: report.with(findings: expected, of: Self.tieTool).findings,
            reversed: report.with(findings: expected.reversed(), of: Self.tieTool).findings
        ))
    }

    @Test("findings alike but for how a string is spelled sort by the strings' UTF-8 bytes")
    func tiesBySpelling() throws {
        let report = try Self.scannedReport()
        // "cafe" with a combining acute (e, then U+0301) and with a
        // precomposed é (U+00E9) are equal strings, but 0x65 comes before
        // 0xC3: the decomposed one first, in the message and in an owner.
        let decomposed = "cafe\u{301}"
        let precomposed = "caf\u{E9}"
        let expected = [
            Self.tied(message: decomposed),
            Self.tied(message: precomposed),
            Self.tied(locations: [Self.place(target: .function, owner: "Lib::\(decomposed)()")]),
            Self.tied(locations: [Self.place(target: .function, owner: "Lib::\(precomposed)()")])
        ]

        #expect(try Self.checkSpelledOrder(
            expected,
            forward: report.with(findings: expected, of: Self.tieTool).findings,
            reversed: report.with(findings: expected.reversed(), of: Self.tieTool).findings
        ))
    }

    @Test("""
        of two findings whose texts String compares neither less nor equal, exactly one comes first, the one whose \
        bytes do: in the first location's file, in the message, and in a later location's file
        """)
    func noFindingsBeforeEachOther() {
        // On this runtime `String` reads "cafe" with a combining acute
        // and "cafés" with a precomposed é as neither less, greater nor
        // equal; their UTF-8 bytes put the decomposed one first (0x65
        // before 0xC3).
        let decomposed = "cafe\u{301}"
        let longer = "caf\u{E9}s"
        let pairs = [
            (Self.tied(locations: [Self.place(decomposed)]), Self.tied(locations: [Self.place(longer)])),
            (Self.tied(message: decomposed), Self.tied(message: longer)),
            (
                Self.tied(locations: [Self.place(), Self.place(decomposed)]),
                Self.tied(locations: [Self.place(), Self.place(longer)])
            )
        ]

        for (first, second) in pairs {
            #expect(PackageScanner.findingOrder(first, second), "\(first.message) at \(first.locations.map(\.file))")
            #expect(
                PackageScanner.findingOrder(second, first) == false,
                "\(second.message) at \(second.locations.map(\.file))"
            )
        }
    }

    @Test("""
        findings holding "cafe" with a combining acute, "café" and "cafés" in the first location's file, the tool, \
        the rule, the message, the severity, the category, the symbol, a later location's file or an owner sort to \
        one list, by their bytes, from every input order
        """)
    func spellingsSortFromEveryOrder() throws {
        let report = try Self.scannedReport()
        // In bytes the decomposed spelling comes first, then the
        // precomposed one, then the longer text; `String` puts the second
        // before the third but neither the first nor the third first, so a
        // sort by it depends on the order the findings come in. The report
        // lists the added findings whatever their tool, so the tool's group
        // goes through it like the rest.
        let texts = ["cafe\u{301}", "caf\u{E9}", "caf\u{E9}s"]
        let groups = [
            texts.map { Self.tied(locations: [Self.place($0)]) },
            texts.map { Self.tied(tool: $0) },
            texts.map { Self.tied(rule: $0) },
            texts.map { Self.tied(message: $0) },
            texts.map { Self.tied(severity: $0) },
            texts.map { Self.tied(category: $0) },
            texts.map { Self.tied(symbol: $0) },
            texts.map { Self.tied(locations: [Self.place(), Self.place($0)]) },
            texts.map { Self.tied(locations: [Self.place(target: .type, owner: $0)]) }
        ]

        for expected in groups {
            for order in Self.permutations(of: Array(expected.indices)) {
                let listed = report.with(findings: order.map { expected[$0] }, of: Self.tieTool).findings

                #expect(try Self.encoded(listed) == Self.encoded(expected), "listed from the order \(order)")
            }
        }
    }
}
