//
//  ComplexityOutput.swift
//  coupling-probe
//
//  A record's complexity scores without their increments, so the checker
//  can confirm its join pairs the records the scan scored.
//

import SwiftCodeMetrics

/// The scores of one record.
struct ComplexityOutput: Encodable {
    /// Cognitive complexity.
    let cognitive: Int
    /// The decision count.
    let decisionCount: Int
    /// The SwiftLint-compatible count.
    let swiftLintCompatible: Int
    /// The deepest nesting.
    let maxNesting: Int
    /// Whether the body has syntax errors.
    let hasSyntaxErrors: Bool

    /// The scores of `scores`.
    init(_ scores: ComplexityScores) {
        cognitive = scores.cognitive
        decisionCount = scores.decisionCount
        swiftLintCompatible = scores.swiftLintCompatible
        maxNesting = scores.maxNesting
        hasSyntaxErrors = scores.hasSyntaxErrors
    }
}
