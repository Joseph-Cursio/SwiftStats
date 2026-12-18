//
//  CrossCheckFactsGenTests+Floors.swift
//  SwiftStatsCoreTests
//
//  Whether what each property over `CrossCheckFactsGen.drawn` must reach
//  comes often enough for its runs (design D14). The census' own test pins
//  each count.
//

@testable import SwiftStatsCore
import Testing

/// The counts of `CrossCheckFactsGenTests.census` against the runs that rely
/// on them: each label a property must reach, and for the comparison of the
/// kinds every label there is, comes in so many of the thousand draws that
/// the property's runs miss it with a chance under D14's, and half as often
/// again.
extension CrossCheckFactsGenTests {
    /// What one property must reach.
    struct Requirement: Sendable, CustomTestStringConvertible {
        /// What the property checks.
        let subject: String
        /// The labels it must reach.
        let labels: [String]
        /// Its base runs.
        let runs: Int

        /// What the property checks, and its runs.
        var testDescription: String {
            "\(subject), \(runs) runs"
        }
    }

    /// The runs the property of the summaries makes, as the set model's does.
    static let shapeRuns = CrossCheckPBT.modelRuns

    /// What each property must reach, by what it checks.
    static let required = [
        Requirement(
            subject: "the items' order",
            labels: CrossCheckShapePBT.orderAntecedents,
            runs: CrossCheckShapePBT.orderRuns
        ),
        Requirement(
            subject: "the items' fields",
            labels: CrossCheckShapePBT.fieldAntecedents,
            runs: CrossCheckShapePBT.fieldRuns
        ),
        Requirement(
            subject: "the sets",
            labels: CrossCheckPBT.modelAntecedents + CrossCheckFactsGen.itemSetLabels,
            runs: CrossCheckPBT.modelRuns
        ),
        Requirement(subject: "the summaries", labels: CrossCheckFactsGen.summaryLabels, runs: shapeRuns),
        Requirement(
            subject: "the kinds",
            labels: CrossCheckPBT.referenceAntecedents + census.keys.sorted(),
            runs: CrossCheckPBT.referenceRuns
        )
    ]

    @Test("each label a property must reach comes often enough for its runs", arguments: required)
    func labelsComeOften(required: Requirement) {
        let rare = required.labels.filter { Double(Self.census[$0] ?? 0) < Self.floor(runs: required.runs) }

        #expect(rare.isEmpty)
    }
}
