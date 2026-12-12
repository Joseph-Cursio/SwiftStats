//
//  SyntaxPathsCensusTests.swift
//  SwiftStatsCoreTests
//
//  The censuses of `SyntaxPathsPBT.walkCases` and `reductionCases` (M7b
//  PBT round 2, design-v2 §2.1's censuses): from the census seed, a
//  thousand cases reach each class `oneCallPathIsTheWalk`, and each class
//  `reducedWalkIsTheWholeWalk`, requires an exact number of times. The
//  cases zip a draft with the property's own decisions (SwiftLint's
//  setting; what the walk leaves out, a C99 clash and the records' order),
//  so their drafts are not `SyntaxModuleGenTests`' thousand, and the draft
//  labels are counted again here. The counts hold under this engine's
//  generator code.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The censuses of the walk's and the reduction's cases.
@Suite("Syntax paths census")
struct SyntaxPathsCensusTests {
    /// How many of the thousand cases reach each required class.
    static let census: [String: Int] = [
        SyntaxPathsPBT.walkedTestTarget: 160,
        SyntaxPathsPBT.importsShowFileOrder: 241,
        SyntaxModuleDraft.nfcOrderDiffers: 313,
        SyntaxModuleDraft.dashedTarget: 322,
        SyntaxPathsPBT.ignoresCases: 506,
        SyntaxModuleDraft.severalTargets: 655
    ]

    /// How many of the thousand reduction cases reach each class
    /// `reducedWalkIsTheWholeWalk` requires.
    static let reductionCensus: [String: Int] = [
        SyntaxPathsPBT.strayRecords: 195,
        SyntaxPathsPBT.sharedIdentity: 236,
        SyntaxPathsPBT.reversedParts: 271,
        SyntaxPathsPBT.unwalkedRecords: 296,
        SyntaxPathsPBT.severalWalked: 544
    ]

    @Test("a thousand cases from the census seed reach each class the walk's property requires exactly so often")
    func walkClasses() throws {
        var random = SyntaxModuleGenTests.seeded
        var counts = Dictionary(uniqueKeysWithValues: SyntaxPathsPBT.walkAntecedents.map { ($0, 0) })
        for _ in 0..<SyntaxModuleGenTests.draws {
            let walkCase = try SyntaxPathsPBT.walkCases.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            let targets = SyntaxPathsPBT.oneCallTargets(of: walkCase.draft)
            for label in SyntaxPathsPBT.walkLabels(of: walkCase, targets: targets) where counts[label] != nil {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
    }

    @Test("a thousand cases from the census seed reach each class the reduction's property requires exactly so often")
    func reductionClasses() throws {
        var random = SyntaxModuleGenTests.seeded
        var counts = Dictionary(uniqueKeysWithValues: SyntaxPathsPBT.reductionAntecedents.map { ($0, 0) })
        for _ in 0..<SyntaxModuleGenTests.draws {
            let reductionCase = try SyntaxPathsPBT.reductionCases.run(
                using: &random,
                limit: SyntaxModuleGenTests.attempts
            )
            for label in SyntaxPathsPBT.reductionLabels(of: reductionCase) where counts[label] != nil {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.reductionCensus)
    }
}
