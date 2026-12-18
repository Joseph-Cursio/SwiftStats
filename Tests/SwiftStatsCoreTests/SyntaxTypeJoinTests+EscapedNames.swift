//
//  SyntaxTypeJoinTests+EscapedNames.swift
//  SwiftStatsCoreTests
//
//  Types declared with an escaped name (M7b, design §3.2, §3.6): a known
//  issue.
//

@testable import SwiftStatsCore
import Testing

/// The type record of ``struct `Default` {}`` is named with its backticks
/// and SwiftCodeMetrics' path without them, so the join, which compares the
/// two texts, finds no record for the type or for one nested in it. Neither
/// is stored, their edges are dropped, and the scan warns of each. Design
/// §3.2 joins every type to its records, so the join should hold. Which of
/// the two spellings the stored identity then takes awaits the owner's
/// ruling, so nothing here expects a name.
extension SyntaxTypeJoinTests {
    /// Sources whose one edge starts at a type with an escaped name, and at
    /// a type nested in one.
    static let escapedSources = [
        "struct `Default` {\n    var other: Other?\n}\n\nstruct Other {}\n",
        "enum `Default` {\n    struct Inner {\n        var other: Other?\n    }\n}\n\nstruct Other {}\n"
    ]

    @Test(
        "a type declared with an escaped name joins its record as one with a plain name does (a known issue)",
        arguments: escapedSources
    )
    func escapedNamesJoin(source: String) throws {
        let plain = try SyntaxCouplingHarness.single(source.replacing("`Default`", with: "Standard")).built()
        let escaped = try SyntaxCouplingHarness.single(source).built()

        #expect(plain.report.typeEdges.count == 1)
        #expect(plain.warnings.isEmpty)
        withKnownIssue("the join compares the record's name, backticks included, with SwiftCodeMetrics' path") {
            #expect(escaped.report.types.count == plain.report.types.count)
            #expect(escaped.report.typeEdges.count == plain.report.typeEdges.count)
            #expect(escaped.warnings.isEmpty)
        }
    }
}
