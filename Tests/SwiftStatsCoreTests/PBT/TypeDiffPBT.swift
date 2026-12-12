import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The per-type block of a diff (M7b design §8.2, §9.4): over pairs of
/// drafted packages (`SyntaxModulePair`: a draft and a few edits of it),
/// each measured as a scan measures it, `TypeMetrics.deltas(a, b)` is
/// `deltas(b, a)` negated: the same types, added and removed swapped,
/// each changed type's metrics with their two values swapped and its
/// facts read backwards; and a side diffed against itself gives no delta.
/// Examples and meta-tests feeding planted defects' blocks to the check
/// follow the property.
@Suite("Type diff: properties", .tags(.pbt))
struct TypeDiffPBT {
    /// The base runs, over the engine's 100: each run measures two
    /// packages. Its rarest required class, a type added, comes in 178 of
    /// `SyntaxModuleGenTests`' 1,000 pairs. Design D14's 10⁻⁶ asks for 71
    /// runs; with M7b PBT round 2's 1.5× margin (design-v2 §2.3) it asks
    /// ln(10⁻⁶)/ln(1 − 0.178/1.5) = 109.4, so 110 (100 until round 2's
    /// PR 1). 110 runs miss it with chance `(1 - 0.178)^110`, about
    /// 4.3 × 10⁻¹⁰.
    static let runs = 110
    /// The classes the property must reach: the pair census's four.
    static let antecedents = [
        SyntaxModulePair.added, SyntaxModulePair.removed, SyntaxModulePair.kindChanged, SyntaxModulePair.referenceAdded
    ]

    /// Two files: a type that changes kind and gains an edge (so its
    /// target gains a referrer), one that goes, one that comes.
    static let before = """
        struct Kept {}
        struct Changing {}
        struct Leaving {}

        """
    /// The second file.
    static let after = """
        struct Kept {}
        class Changing { let kept: Kept? = nil }
        struct Arriving {}

        """

    /// `text` measured alone.
    static func types(of text: String) throws -> [SyntaxTypeValues] {
        try SyntaxCouplingPBT.measuredSource(text).coupling.report.types
    }

    /// `draft`'s stored types, as a scan measures them.
    static func types(_ draft: SyntaxModuleDraft) throws -> [SyntaxTypeValues] {
        let made = try CouplingPackage(draft)
        defer { made.remove() }
        return PackageScanner.measure(
            made.targets,
            root: made.root,
            configuration: SyntaxCouplingPBT.configuration,
            moduleNames: made.names,
            platformTable: SyntaxCouplingPBT.table
        )
        .coupling.report.types
    }

    /// `fact`, `<name>: <old> → <new>`, read backwards.
    static func reversed(_ fact: String) -> String {
        guard let colon = fact.range(of: ": "), let arrow = fact.range(of: " → ") else {
            return fact
        }
        let name = fact[..<colon.lowerBound]
        return "\(name): \(fact[arrow.upperBound...]) → \(fact[colon.upperBound..<arrow.lowerBound])"
    }

    /// `delta` negated: added and removed swapped, every metric's values
    /// swapped, every fact read backwards.
    static func negated(_ delta: TypeDelta) -> TypeDelta {
        let status: TypeDelta.Status = switch delta.status {
        case .added:
            .removed

        case .removed:
            .added

        case .changed:
            .changed
        }
        return TypeDelta(
            identity: delta.identity,
            status: status,
            metrics: delta.metrics.map { MetricDelta(metric: $0.metric, before: $0.after, after: $0.before) },
            facts: delta.facts.map(reversed)
        )
    }

    /// Whether `backward`, `deltas(b, a)`, is `forward`, `deltas(a, b)`,
    /// negated, and `selfDiffs`, each side against itself, are empty.
    /// Records an issue per law that fails.
    static func checkAntisymmetric(forward: [TypeDelta], backward: [TypeDelta], selfDiffs: [[TypeDelta]]) -> Bool {
        let negated = forward.map(negated)
        let text = { (deltas: [TypeDelta]) in
            deltas.map { "\($0.identity.typePath) \($0.status)" }.joined(separator: "; ")
        }
        return FunctionIdentityPBT.holds(
            [
                (
                    backward == negated,
                    "gives deltas(b, a) [\(text(backward))] apart from deltas(a, b) negated [\(text(negated))]"
                ),
                (selfDiffs.allSatisfy(\.isEmpty), "lists types of a side diffed against itself: \(selfDiffs.map(text))")
            ],
            subject: "the per-type diff"
        )
    }

    /// Invariant: `deltas(a, b)` is `deltas(b, a)` negated (added and
    /// removed swapped, metric values swapped, facts read backwards), and
    /// `deltas(a, a)` is empty.
    /// Why it holds: design §8.2 (types pair by full identity; a metric's
    /// delta is its two values; a fact reads old → new; a null on either
    /// side is no delta, so none appears one way only).
    /// Why it might not: a delta taking the new side's identity, a fact
    /// built from one side, a metric compared one way only; pairs reach
    /// added, removed and re-kinded types and moved edges.
    /// Oracle: metamorphic (the pair reversed); planted defects: the
    /// statuses not swapped, metric values not swapped, an unchanged type
    /// listed (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "deltas(a, b) is deltas(b, a) negated, statuses swapped, and a side diffed against itself is empty",
        .timeLimit(PBTBudget.timeLimit)
    )
    func diffIsAntisymmetric() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.runs), input: SyntaxModuleGen.pair) { pair in
            PBTTrace.note(pair)
            pair.labels.forEach(tally.fire)
            guard let old = try? Self.types(pair.first), let new = try? Self.types(pair.second) else {
                Issue.record("a drafted package couldn't be written")
                return
            }
            let checked = Self.checkAntisymmetric(
                forward: TypeMetrics.deltas(old, new),
                backward: TypeMetrics.deltas(new, old),
                selfDiffs: [TypeMetrics.deltas(old, old), TypeMetrics.deltas(new, new)]
            )
            if checked == false {
                PBTTrace.firstFailure(pair, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.antecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a re-kinded type gaining an edge, its new referrer, a removed and an added type diff antisymmetrically")
    func pairExample() throws {
        let old = try Self.types(of: Self.before)
        let new = try Self.types(of: Self.after)
        let forward = TypeMetrics.deltas(old, new)

        #expect(Self.checkAntisymmetric(forward: forward, backward: TypeMetrics.deltas(new, old), selfDiffs: []))
        #expect(forward.map { "\($0.identity.typePath) \($0.status)" } == [
            "Arriving added", "Changing changed", "Kept changed", "Leaving removed"
        ])
        #expect(forward[1].facts == ["kind: struct → class", "lcom4: no_stored_properties → fewer_than_two_members"])
        #expect(forward[2].metrics.map(\.metric) == ["caWithinModule"])
    }

    @Test("the first seeded pair with every edit class diffs antisymmetrically, and each side against itself is empty")
    func seededExample() throws {
        var random = SyntaxModuleGenTests.seeded
        var found: SyntaxModulePair?
        for _ in 0..<SyntaxModuleGenTests.draws where found == nil {
            let pair = try SyntaxModuleGen.pair.run(using: &random, limit: SyntaxModuleGenTests.attempts)
            found = Set(Self.antecedents).isSubset(of: pair.labels) ? pair : nil
        }
        let pair = try #require(found)
        let old = try Self.types(pair.first)
        let new = try Self.types(pair.second)

        #expect(Self.checkAntisymmetric(
            forward: TypeMetrics.deltas(old, new),
            backward: TypeMetrics.deltas(new, old),
            selfDiffs: [TypeMetrics.deltas(old, old), TypeMetrics.deltas(new, new)]
        ))
        #expect(TypeMetrics.deltas(old, new).isEmpty == false)
    }

    @Test("a planted defect's deltas fail diffIsAntisymmetric's laws")
    func defectsDetected() throws {
        let old = try Self.types(of: Self.before)
        let new = try Self.types(of: Self.after)
        let forward = TypeMetrics.deltas(old, new)
        let backward = TypeMetrics.deltas(new, old)
        let unswapped = backward.map { delta in
            TypeDelta(
                identity: delta.identity,
                status: delta.status,
                metrics: delta.metrics.map { MetricDelta(metric: $0.metric, before: $0.after, after: $0.before) },
                facts: delta.facts
            )
        }
        let kept = try #require(old.first)

        PlantedDefect.expectDetected("the statuses not swapped", sourceLocation: #_sourceLocation) {
            Self.checkAntisymmetric(forward: forward, backward: forward, selfDiffs: [])
        }
        PlantedDefect.expectDetected("metric values not swapped", sourceLocation: #_sourceLocation) {
            Self.checkAntisymmetric(forward: forward, backward: unswapped, selfDiffs: [])
        }
        PlantedDefect.expectDetected("an unchanged type listed", sourceLocation: #_sourceLocation) {
            Self.checkAntisymmetric(
                forward: forward,
                backward: backward,
                selfDiffs: [[TypeMetrics.unmatched(kept, status: .changed)]]
            )
        }
    }
}
