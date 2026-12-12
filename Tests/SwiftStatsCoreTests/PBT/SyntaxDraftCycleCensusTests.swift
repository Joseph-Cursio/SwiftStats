import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The census of `SyntaxDraftModel`'s cycle classes (M7b PBT round 2,
/// design-v2 §2.1's censuses): from the census seed, a thousand drafts
/// reach each class `SyntaxDraftPBT.modelCycleLabels` reads off the model's
/// cycles an exact number of times. R2.2 fires these, so its run count
/// rests on them. The draft's own cycle labels (`SyntaxModuleGenTests`'
/// census: 424, 156 and 80) read the kept references, not the text, and
/// differ. The counts hold under this engine's generator code and this
/// model.
@Suite("Syntax draft cycle census")
struct SyntaxDraftCycleCensusTests {
    /// How many of the thousand drafts reach each class.
    static let census: [String: Int] = [
        SyntaxDraftPBT.modelTwoCycle: 454,
        SyntaxDraftPBT.modelLongCycle: 194,
        SyntaxDraftPBT.modelSameSize: 98
    ]

    @Test("a thousand drafts from the census seed reach each of the model's cycle classes exactly so often")
    func cycleClasses() throws {
        var random = SyntaxModuleGenTests.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<SyntaxModuleGenTests.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            for label in SyntaxDraftPBT.modelCycleLabels(SyntaxDraftModel.cycles(of: draft)) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
    }
}
