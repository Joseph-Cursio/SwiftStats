//
//  ComplexityScorer.swift
//  SwiftStatsCore
//
//  SwiftStats' copy of SwiftCodeMetrics' complexity scores (PRD §7.3), and
//  the versions behind the scores and the coupling values. The scores come
//  from the syntax walk's records (`SyntaxWalk`), joined to the function
//  records by position (`SyntaxRecordJoin`); SwiftCodeMetrics' file pass
//  scores a file exactly as `functionMetrics` did (M7b, design §1.6).
//

import SwiftCodeMetrics

/// SwiftCodeMetrics' scores and versions, as SwiftStats records them.
enum ComplexityScorer {
    /// The SwiftCodeMetrics versions behind the scores and the coupling
    /// values, with `platformTable`, the SDK version of the platform table
    /// the scan passes (`missing` when it found none): SwiftCodeMetrics
    /// reports a table only from a module pass, so the one SwiftStats
    /// passes is authoritative (M7b, design §4).
    static func metricsInfo(ignoresCaseStatements: Bool, platformTable: String) -> MetricsInfo {
        let version = SwiftCodeMetrics.version
        return MetricsInfo(
            library: version.library,
            complexityDefinition: version.complexityDefinition,
            swiftLintReference: version.swiftLintReference,
            swiftLintIgnoresCaseStatements: ignoresCaseStatements,
            couplingDefinition: version.couplingDefinition,
            platformTable: platformTable,
            swiftSyntax: version.swiftSyntax
        )
    }

    /// SwiftStats' copy of the library's scores.
    static func complexity(of scores: ComplexityScores) -> FunctionComplexity {
        let builder: String?
        switch scores.resultBuilderHint {
        case .attribute(let name), .opaqueResult(let name):
            builder = name

        case nil:
            builder = nil
        }
        return FunctionComplexity(
            cognitive: scores.cognitive,
            decisionCount: scores.decisionCount,
            swiftLintCompatible: scores.swiftLintCompatible,
            swiftLintScored: scores.swiftLintScoresKind,
            maxNesting: scores.maxNesting,
            resultBuilder: builder,
            hasSyntaxErrors: scores.hasSyntaxErrors
        )
    }
}
