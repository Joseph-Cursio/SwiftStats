import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What M2's coverage carry model draws (design §5.1, D14): the catalogue
/// over its bases, each perturbation changing H or S, each compared
/// perturbation of a record of S's its own record, and ignoring closed
/// (what a set's carry ignores has no effect alone), and, from a fixed
/// seed, how often a case holds each perturbation, each label, the
/// held-side commands, each tree and each class the property tallies. The counts hold under this
/// engine's generator code and this standard library; a change to either,
/// or to the catalogue or `CarryGen`'s ranges, redraws them.
@Suite("Coverage carry catalogue")
struct CoverageCarryGenTests {
    /// The cases the meta-test draws: design D14's thousand.
    static let draws = 1_000
    /// What the meta-test counts for a compared perturbation.
    static let compared = "compared"
    /// What it counts for an ignored one.
    static let ignored = "ignored"
    /// What it counts for a held-side command.
    static let heldSide = "held-side"
    /// How often each perturbation occurs in the thousand cases.
    static let perturbationCounts = [
        "columnsMoved": 150,
        "familyChanged": 176,
        "findingAdded": 147,
        "heldOutsideGit": 152,
        "heldRowRemoved": 166,
        "helperRowRemoved": 182,
        "iteratorRowRemoved": 167,
        "linksRuleChanged": 165,
        "mapRuleChanged": 178,
        "otherChanges": 181,
        "otherOptionChanged": 147,
        "ownRunBackfill": 164,
        "ownRunFailed": 159,
        "ownRunSkipped": 174,
        "recordAdded": 175,
        "recordGone": 157,
        "recordGrown": 155,
        "recordMoved": 190,
        "recordRefiled": 173,
        "recordRenamed": 172,
        "recordResized": 142,
        "roleChanged": 149,
        "scanOutsideGit": 176,
        "testRecordAdded": 190,
        "testRecordMoved": 171,
        "treeFlipped": 183,
        "typeMoved": 170
    ]
    /// How often each tree, label, held-side command and each class
    /// occurs in the thousand cases.
    static let classCounts = [
        "clean tree": 524,
        "dirty tree": 476,
        Self.compared: 2_769,
        Self.ignored: 1_742,
        Self.heldSide: 515,
        CoverageCarryCase.someIgnored: 887,
        CoverageCarryCase.onlyIgnored: 20,
        CoverageCarryCase.severalCompared: 879,
        CoverageCarryCase.stateAndKey: 620,
        CoverageCarryCase.heldAndAdded: 436,
        CoverageCarryCase.heldSide: 440,
        CoverageCarryCase.unheldEdited: 47,
        CoverageCarryCase.askedSkip: 150
    ]

    @Test("on each base, every target is one record, and H holds exactly the production records, with their spans")
    func targets() throws {
        for base in try CoverageCarryBase.all() {
            let records = base.scan.report.records
            for target in CoverageCarryTarget.allCases {
                #expect(records.count(where: target.matches) == 1, "\(target)")
            }
            let production = Set(records.filter { $0.role == .production }.map(\.key))
            #expect(Set(base.held.coverage.report.records.map(\.key)) == production)
            #expect(Set(base.held.spans.keys) == production)
            #expect(base.held.spans[base.key(of: .kit)]?.file == "Sources/Kit/Kit.swift")
        }
    }

    @Test("""
        on each base, each perturbation changes H or S, ten are ignored, compared ones of a record of S's each have \
        their own, held-side ones remove rows H holds, and the added and renamed keys are new, the added one before \
        every key
        """)
    func catalogue() throws {
        let catalogue = CarryGen.CoveragePerturbation.allCases
        for base in try CoverageCarryBase.all() {
            for perturbation in catalogue {
                let perturbed = base.applying([perturbation])
                let changed = CoverageCarryBase.same(perturbed.held, base.held) == false || perturbed.scan != base.scan
                #expect(changed, "\(perturbation)")
            }
            let production = Set(base.held.spans.keys)
            let alone = catalogue.filter { $0.effects(in: base, among: [$0]).isEmpty == false }
            let comparedTargets = alone.filter { $0.isHeldSide == false }.compactMap(\.target)
            #expect(Set(comparedTargets).count == comparedTargets.count)
            let heldTargets = catalogue.filter(\.isHeldSide).compactMap(\.target)
            #expect(heldTargets.count == 3 && Set(heldTargets).count == 3)
            #expect(heldTargets.allSatisfy { base.holds(base.key(of: $0)) })
            #expect(production.allSatisfy { CarryGen.addedKey < $0 })
            let renamed = CarryGen.renamed(base.key(of: .subscriptDeclaration))
            #expect(renamed != base.key(of: .subscriptDeclaration) && production.contains(renamed) == false)
            #expect(catalogue.count - alone.count == 10)
        }
    }

    @Test("""
        on each base, the perturbations a pair's carry ignores have no effect together, and the walk reaches H \
        holding no coverage of a record S edits in four pairs, each carrying
        """)
    func ignoringIsClosed() throws {
        let catalogue = CarryGen.CoveragePerturbation.allCases
        for base in try CoverageCarryBase.all() {
            var unheld: [String] = []
            for first in catalogue.indices {
                for indices in CarryGen.walk(count: catalogue.count, first: first) {
                    let input = CoverageCarryCase(tree: base.tree, perturbations: indices.map { catalogue[$0] })
                    let carried = CoverageCarryCase(tree: base.tree, perturbations: input.ignored(in: base))
                    #expect(carried.effects(in: base).isEmpty, "\(input.testDescription)")
                    if input.labels(in: base).contains(CoverageCarryCase.unheldEdited) {
                        unheld.append(input.testDescription)
                        #expect(input.effects(in: base).isEmpty, "\(input.testDescription)")
                    }
                }
            }
            #expect(unheld.count == 4, "\(unheld)")
        }
    }

    @Test("""
        a thousand cases reach each perturbation, label, held-side command, tree and class of the coverage carry \
        model an exact number of times
        """)
    func classes() throws {
        let bases = try CoverageCarryBase.all()
        var random = Xoshiro(seed: (1, 2, 3, 4))
        var perturbations: [String: Int] = [:]
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let input = try CarryGen.coverageCases.run(using: &random, limit: 1)
            let base = try #require(bases.first { $0.tree == input.tree })
            counts["\(input.tree) tree", default: 0] += 1
            for perturbation in input.perturbations {
                perturbations["\(perturbation)", default: 0] += 1
                let effects = perturbation.effects(in: base, among: input.perturbations)
                counts[effects.isEmpty ? Self.ignored : Self.compared, default: 0] += 1
                if perturbation.isHeldSide {
                    counts[Self.heldSide, default: 0] += 1
                }
            }
            for label in input.labels(in: base) {
                counts[label, default: 0] += 1
            }
        }

        #expect(perturbations == Self.perturbationCounts)
        #expect(counts == Self.classCounts)
    }
}
