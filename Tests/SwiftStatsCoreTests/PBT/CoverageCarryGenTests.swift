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
        "columnsMoved": 180,
        "familyChanged": 192,
        "findingAdded": 180,
        "heldOutsideGit": 214,
        "heldRowRemoved": 203,
        "helperRowRemoved": 184,
        "iteratorRowRemoved": 183,
        "linksRuleChanged": 178,
        "mapRuleChanged": 165,
        "otherChanges": 174,
        "otherOptionChanged": 179,
        "ownRunFailed": 185,
        "recordAdded": 181,
        "recordGone": 166,
        "recordGrown": 148,
        "recordMoved": 177,
        "recordRefiled": 184,
        "recordRenamed": 189,
        "recordResized": 151,
        "roleChanged": 203,
        "scanOutsideGit": 157,
        "testRecordAdded": 187,
        "testRecordMoved": 172,
        "treeFlipped": 184,
        "typeMoved": 195
    ]
    /// How often each tree, label, held-side command and each class
    /// occurs in the thousand cases.
    static let classCounts = [
        "clean tree": 524,
        "dirty tree": 476,
        Self.compared: 2_913,
        Self.ignored: 1_598,
        Self.heldSide: 570,
        CoverageCarryCase.someIgnored: 859,
        CoverageCarryCase.onlyIgnored: 19,
        CoverageCarryCase.severalCompared: 903,
        CoverageCarryCase.stateAndKey: 661,
        CoverageCarryCase.heldAndAdded: 472,
        CoverageCarryCase.heldSide: 482,
        CoverageCarryCase.unheldEdited: 64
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
        on each base, each perturbation changes H or S, eight are ignored, compared ones of a record of S's each have \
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
            #expect(catalogue.count - alone.count == 8)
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
