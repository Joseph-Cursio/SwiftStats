//
//  DiagnosticGroupTests.swift
//  SwiftStatsCoreTests
//
//  A diagnostic's group inside other groups, as the compiler names those
//  of data races, `[#RegionIsolation::SendingRisksDataRace]` (issue 137),
//  a name with a dash, as Swift 6.3 writes `[#no-usage]`, and the brackets that look like one and aren't.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Groups whose names are joined by `::` or hold dashes, on hand-written
/// lines.
@Suite("Diagnostic groups")
struct DiagnosticGroupTests {
    /// A package root as the compiler spells it.
    private static let root = "/work/Pkg"

    /// The diagnostics of a standard error of `lines`.
    private static func diagnostics(_ lines: [String]) -> [BuildDiagnostic] {
        BuildOutputReader.read(stderr: Data(lines.map { $0 + "\n" }.joined().utf8), log: Data()).diagnostics
    }

    @Test(
        "a group inside others is read whole, with the ID before it (issue 137)",
        arguments: [
            "RegionIsolation::SendingRisksDataRace", "RegionIsolation::SendingClosureRisksDataRace", "A::B2::C",
            "A::with-dash"
        ]
    )
    func nestedGroup(group: String) throws {
        let found = Self.diagnostics([
            "\(Self.root)/A.swift:3:55: warning: sending 'x' risks causing data races [some_race] [#\(group)]",
            "not part of the message"
        ])
        let diagnostic = try #require(found.first)
        #expect(diagnostic.message == "sending 'x' risks causing data races")
        #expect(diagnostic.identifier == "some_race")
        #expect(diagnostic.group == group)
    }

    @Test(
        "a group's name can hold dashes, as Swift 6.3 writes it, with or without an ID before it",
        arguments: ["no-usage", "a-b-2"], ["some_id", nil]
    )
    func dashedGroup(group: String, identifier: String?) throws {
        let suffix = identifier.map { " [\($0)]" } ?? ""
        let found = Self.diagnostics(["\(Self.root)/A.swift:3:55: warning: words\(suffix) [#\(group)]"])
        let diagnostic = try #require(found.first)
        #expect(diagnostic.message == "words")
        #expect(diagnostic.identifier == identifier)
        #expect(diagnostic.group == group)
    }

    @Test(
        "brackets that hold anything but names joined by `::` are no group, and stay in the message with the ID",
        arguments: [
            "::", "::Last", "First::", "A::::B", "One:Colon", "Three:::Colons", "A:: B", "-", "-Start", "End-",
            "Two--Dashes", "A::-B", "A-::B"
        ]
    )
    func malformedNestedGroup(group: String) throws {
        let found = Self.diagnostics(["\(Self.root)/A.swift:3:55: warning: words [some_id] [#\(group)]"])
        let diagnostic = try #require(found.first)
        #expect(diagnostic.message == "words [some_id] [#\(group)]")
        #expect(diagnostic.identifier == nil)
        #expect(diagnostic.group == nil)
    }
}
