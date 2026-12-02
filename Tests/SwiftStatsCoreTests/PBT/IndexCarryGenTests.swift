import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What M2's index carry model draws (design §5.1, D14): the catalogue
/// over its bases, each perturbation changing H or S, each compared
/// perturbation of S's its own record field, type or file, each held-side
/// command making ignored exactly the perturbations of what its reader
/// gave, ignoring closed (what a set's carry ignores has no effect alone),
/// and, from a fixed seed, how often a case holds each perturbation, each
/// label, the held-side commands, each tree and each class the property
/// tallies. The counts hold under this engine's generator code and this
/// standard library; a change to either, or to the catalogue or
/// `CarryGen`'s ranges, redraws them.
@Suite("Index carry catalogue")
struct IndexCarryGenTests {
    /// The cases the meta-test draws: design D14's thousand.
    static let draws = 1_000
    /// What the meta-test counts for a compared perturbation.
    static let compared = "compared"
    /// What it counts for an ignored one.
    static let ignored = "ignored"
    /// What it counts for a held-side command.
    static let heldSide = "held-side"
    /// How many perturbations the carry ignores on their own.
    static let ignoredAlone = 15
    /// How often each perturbation occurs in the thousand cases.
    static let perturbationCounts = [
        "alphaShifted": 71,
        "blankUnscanned": 79,
        "buildMapRule": 83,
        "buildWarningsRule": 85,
        "familyChanged": 97,
        "familyGone": 88,
        "familyKept": 87,
        "fileAdded": 67,
        "fileChanged": 95,
        "fileLinesChanged": 100,
        "fileUnscanned": 95,
        "fromFamilyGone": 83,
        "heldFindingChanged": 86,
        "heldHashMissing": 78,
        "heldOutsideGit": 77,
        "heldUSRChanged": 86,
        "indexFailed": 91,
        "indexReferencesRule": 76,
        "indexSkipped": 82,
        "indexTypesRule": 88,
        "indexUSRRule": 92,
        "indexUnitsRule": 75,
        "innerShifted": 71,
        "lateRecordAdded": 78,
        "metricsChanged": 79,
        "openShifted": 84,
        "otherChanges": 90,
        "ownBuildFailed": 89,
        "ownBuildSkipped": 88,
        "peekNested": 75,
        "peripheryClassesRule": 93,
        "peripheryFailed": 65,
        "peripheryMapRule": 93,
        "peripherySkipped": 75,
        "readerOptionChanged": 90,
        "recordAdded": 83,
        "recordColumn": 84,
        "recordGone": 79,
        "recordRefiled": 97,
        "recordRenamed": 81,
        "recordResized": 68,
        "roleChanged": 62,
        "scanFindingAdded": 65,
        "scanOutsideGit": 88,
        "testRecordAdded": 74,
        "testRecordMoved": 85,
        "treeFlipped": 88,
        "typeAdded": 76,
        "typeAddedEarlier": 71,
        "typeChanged": 80,
        "typeFamilyGone": 84,
        "typeFileChanged": 69,
        "typeGone": 86,
        "typeMetricsChanged": 88,
        "typeMoved": 72
    ]
    /// How often each tree, label, held-side command and each class
    /// occurs in the thousand cases.
    static let classCounts = [
        "clean tree": 524,
        "dirty tree": 476,
        Self.compared: 3_165,
        Self.ignored: 1_346,
        Self.heldSide: 313,
        IndexCarryCase.someIgnored: 765,
        IndexCarryCase.onlyIgnored: 7,
        IndexCarryCase.severalCompared: 924,
        IndexCarryCase.stateAndKey: 494,
        IndexCarryCase.rulePair: 104,
        IndexCarryCase.heldAndAdded: 206,
        IndexCarryCase.fieldPair: 27,
        IndexCarryCase.recordAndFamily: 145,
        IndexCarryCase.familyAndType: 48,
        IndexCarryCase.typeAndFile: 94,
        IndexCarryCase.missingAndAdded: 16,
        IndexCarryCase.typePair: 6,
        IndexCarryCase.addedTypePair: 3,
        IndexCarryCase.filePair: 20,
        IndexCarryCase.goneFilePair: 5,
        IndexCarryCase.familyPair: 21,
        IndexCarryCase.addedPair: 6,
        IndexCarryCase.heldSide: 285,
        IndexCarryCase.unheldEdited: 93
    ]
    /// The perturbations each held-side command makes ignored.
    static let emptied: [CarryGen.IndexPerturbation: Set<CarryGen.IndexPerturbation>] = [
        .indexFailed: indexGave,
        .indexSkipped: indexGave,
        .peripheryFailed: [.peripheryClassesRule, .peripheryMapRule],
        .peripherySkipped: [.peripheryClassesRule, .peripheryMapRule]
    ]
    /// The perturbations of what H's index gave: its four rules, the
    /// families its references name at either end and its family-type
    /// references name, and its hashes.
    static let indexGave: Set<CarryGen.IndexPerturbation> = [
        .familyGone, .fromFamilyGone, .heldHashMissing, .indexReferencesRule, .indexTypesRule, .indexUnitsRule,
        .indexUSRRule, .typeFamilyGone
    ]
    /// How many ordered pairs of the walk hold a held-side command and a
    /// perturbation it makes ignored, per tree: each of the twenty such
    /// pairs, in both orders.
    static let unheldPairs = 40

    @Test("""
        on each base, every target is one record, H holds every record, type and file of S, its family \
        references name only families S has, the base carries, the added, renamed and family keys and the added \
        types are new, one added key before every key of H's, the files no longer scanned hold no record, and each \
        rule perturbed is one option of H's, each its own check
        """)
    func targets() throws {
        for base in try IndexCarryBase.all() {
            let records = base.scan.report.records
            for target in IndexCarryTarget.allCases {
                #expect(records.count(where: target.matches) == 1, "\(target)")
            }
            #expect(Set(base.held.records.keys) == Set(records.map(\.key)))
            #expect(base.held.types.count == base.scan.report.types.count && base.scan.report.types.count == 3)
            #expect(Set(base.held.files.keys) == Set(base.scan.report.files.map(\.path)))
            let families = Set(base.held.records.values.map(\.family))
            let index = try #require(base.held.index)
            let named = index.familyReferences.flatMap { [$0.fromFamily, $0.toFamily] }
                + index.familyTypeReferences.map(\.family)
            #expect(named.isEmpty == false && named.allSatisfy(families.contains))
            #expect(IndexCarry.refusal(of: base.held, onto: base.scan) == nil)
            #expect(base.held.warnings == [IndexCarrySamples.buildWarning])
            #expect(base.held.records.keys.allSatisfy { IndexCarryBase.addedKey < $0 })
            let fresh = Array(IndexCarryBase.addedKeys.values) + [CarryGen.renamed(IndexCarryTarget.delta.key)]
            #expect(fresh.allSatisfy { base.held.records[$0] == nil })
            #expect(IndexCarryBase.addedKey < IndexCarryBase.lateKey)
            #expect(IndexCarryBase.lateKey < IndexCarryBase.testAddedKey)
            #expect(families.contains(IndexCarryBase.vanishedFamily) == false)
            #expect(families.contains(IndexCarryBase.absentFamily) == false)
            #expect(families.contains(IndexCarryBase.departedFamily) == false)
            #expect(IndexCarryBase.absentFamily < IndexCarryBase.departedFamily)
            #expect(IndexCarryBase.departedFamily < IndexCarryBase.vanishedFamily)
            #expect(families.contains(IndexCarryTarget.open.key))
            let types = Set(base.scan.report.types.map(\.name))
            #expect(types.isDisjoint(with: [IndexCarryBase.extraType, IndexCarryBase.zebraType]))
            #expect(IndexCarryBase.extraType < IndexCarryBase.zebraType)
            #expect(IndexCarryBase.libFile < IndexCarryBase.moreFile)
            let blank = [IndexCarryBase.blankFile, IndexCarryBase.emptyFile]
            #expect(records.allSatisfy { blank.contains($0.file) == false })
            #expect(IndexCarryBase.blankFile < IndexCarryBase.emptyFile)
            let options = Dictionary(base.held.runs.map { ($0.name, $0.options) }) { first, _ in first }
            for rule in CarryGen.indexRules.values {
                #expect(options[rule.collector]?.count { $0.hasPrefix(rule.lead + " ") } == 1, "\(rule.lead)")
            }
            #expect(Set(CarryGen.indexRules.values.map(\.check)).count == CarryGen.indexRules.count)
        }
    }

    @Test("""
        on each base, each perturbation changes H or S, fifteen are ignored on their own, compared ones of S each \
        have their own record field, type or file, and each held-side command makes ignored exactly what its \
        reader gave
        """)
    func catalogue() throws {
        let catalogue = CarryGen.IndexPerturbation.allCases
        for base in try IndexCarryBase.all() {
            for perturbation in catalogue {
                let perturbed = base.applying([perturbation])
                let changed = IndexCarryBase.same(perturbed.held, base.held) == false || perturbed.scan != base.scan
                #expect(changed, "\(perturbation)")
            }
            let alone = catalogue.filter { $0.effects(in: base, among: [$0]).isEmpty == false }
            let fields = alone.compactMap { perturbation in
                perturbation.target.flatMap { target in perturbation.field.map { "\(target) \($0)" } }
            }
            #expect(Set(fields).count == fields.count)
            #expect(catalogue.count - alone.count == Self.ignoredAlone)
            for (command, expected) in Self.emptied {
                #expect(command.isHeldSide)
                let flipped = catalogue.filter { other in
                    other.effects(in: base, among: [other]) != other.effects(in: base, among: [other, command])
                }
                #expect(Set(flipped) == expected, "\(command): \(flipped)")
                #expect(flipped.allSatisfy { $0.effects(in: base, among: [$0, command]).isEmpty })
            }
        }
    }

    @Test("""
        on each base, the perturbations a pair's carry ignores have no effect together, and the walk reaches a \
        held-side command emptying another perturbation in forty pairs, each carrying
        """)
    func ignoringIsClosed() throws {
        let catalogue = CarryGen.IndexPerturbation.allCases
        for base in try IndexCarryBase.all() {
            var unheld: [String] = []
            for first in catalogue.indices {
                for indices in CarryGen.walk(count: catalogue.count, first: first) {
                    let input = IndexCarryCase(tree: base.tree, perturbations: indices.map { catalogue[$0] })
                    let carried = IndexCarryCase(tree: base.tree, perturbations: input.ignored(in: base))
                    #expect(carried.effects(in: base).isEmpty, "\(input.testDescription)")
                    if input.labels(in: base).contains(IndexCarryCase.unheldEdited) {
                        unheld.append(input.testDescription)
                        #expect(input.effects(in: base).isEmpty, "\(input.testDescription)")
                    }
                }
            }
            #expect(unheld.count == Self.unheldPairs, "\(unheld)")
        }
    }

    @Test("""
        a thousand cases reach each perturbation, label, held-side command, tree and class of the index carry \
        model an exact number of times
        """)
    func classes() throws {
        let bases = try IndexCarryBase.all()
        var random = Xoshiro(seed: (1, 2, 3, 4))
        var perturbations: [String: Int] = [:]
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let input = try CarryGen.indexCases.run(using: &random, limit: 1)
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
