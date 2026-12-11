import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the recorded index variant generator draws (M7b design §9.4,
/// census): from a fixed seed, a thousand variants split between the two
/// fixtures and reach each edit action and the edit counts' ends an exact
/// number of times; and a variant's edits change only the occurrences
/// they pick. The counts hold under this engine's generator code; a
/// change to `IndexVariant`'s pools, or to the interpreter, redraws them.
@Suite("Index variant generator")
struct IndexVariantGenTests {
    /// The census.
    static let census: [String: Int] = [
        "an edit drop": 764,
        "an edit dropSymbol": 757,
        "an edit toggleImplicit": 773,
        "fixture coupling": 498,
        "fixture index": 502,
        "no edit": 76,
        "the most edits": 75
    ]

    @Test("a thousand variants reach each fixture, action and edit count end exactly so often")
    func classes() throws {
        var random = SyntaxModuleGenTests.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<SyntaxModuleGenTests.draws {
            let variant = try IndexVariant.drawn.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            var labels: Set<String> = ["fixture \(IndexVariant.fixtures[variant.fixture])"]
            labels.formUnion(variant.edits.map { "an edit \($0.action)" })
            if variant.edits.isEmpty {
                labels.insert("no edit")
            }
            if variant.edits.count == IndexVariant.editCount.upperBound {
                labels.insert("the most edits")
            }
            for label in labels {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
    }

    @Test("a variant with no edit leaves the recording as it is, and one drop takes one reference occurrence")
    func editsApply() throws {
        let harness = try TypeEdgeVariantHarness(.coupling)
        defer { harness.remove() }
        let source = harness.source
        let total = { (recording: RecordedIndexSource) in
            recording.records.values.map(\.occurrences.count).reduce(0, +)
        }
        let unedited = IndexVariant(fixture: 1, edits: []).applied(to: source)
        let dropped = IndexVariant(fixture: 1, edits: [IndexVariant.Edit(pick: 3, action: .drop)]).applied(to: source)
        let toggled = IndexVariant(fixture: 1, edits: [IndexVariant.Edit(pick: 3, action: .toggleImplicit)])
            .applied(to: source)

        #expect(unedited.records == source.records)
        #expect(total(dropped) == total(source) - 1)
        #expect(total(toggled) == total(source) && toggled.records != source.records)
    }
}
