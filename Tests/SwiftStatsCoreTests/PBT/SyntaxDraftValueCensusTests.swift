import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The census of `SyntaxDraftModel`'s value classes (M7b PBT round 2,
/// design-v2 §2.1's censuses): from the census seed, a thousand drafts
/// reach each class `SyntaxDraftPBT.modelValueLabels(of:)` reads off the
/// model's in-edge sources, splits and module values an exact number of
/// times. R2.3 fires these, so its run count rests on them: two in-edge
/// sources sharing a three-part key is its rarest required class, raised
/// for it by `SyntaxModuleGen.siblingLocalRate`; a test importer and a
/// fractional instability are tallied, not required. The counts hold
/// under this engine's generator code and this model.
@Suite("Syntax draft value census")
struct SyntaxDraftValueCensusTests {
    /// How many of the thousand drafts reach each class.
    static let census: [String: Int] = [
        SyntaxDraftPBT.modelSharedSources: 162,
        SyntaxDraftPBT.modelNamespaceTarget: 244,
        SyntaxDraftPBT.modelProtocolTarget: 502,
        SyntaxDraftPBT.modelConcreteTarget: 853,
        SyntaxDraftPBT.modelTestImporter: 60,
        SyntaxDraftPBT.modelFractionalInstability: 119
    ]

    @Test("a thousand drafts from the census seed reach each of the model's value classes exactly so often")
    func valueClasses() throws {
        var random = SyntaxModuleGenTests.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<SyntaxModuleGenTests.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            for label in SyntaxDraftPBT.modelValueLabels(of: draft) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
    }
}
