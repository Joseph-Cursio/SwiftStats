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
    static let ignoredAlone = 16
    /// How often each perturbation occurs in the thousand cases.
    static let perturbationCounts = [
        "alphaShifted": 74,
        "blankUnscanned": 84,
        "buildMapRule": 79,
        "buildWarningsRule": 85,
        "familyChanged": 86,
        "familyGone": 71,
        "familyKept": 96,
        "fileAdded": 77,
        "fileChanged": 87,
        "fileLinesChanged": 80,
        "fileUnscanned": 98,
        "fromFamilyGone": 82,
        "heldFindingChanged": 75,
        "heldHashMissing": 79,
        "heldOutsideGit": 84,
        "heldUSRChanged": 70,
        "indexFailed": 92,
        "indexReferencesRule": 82,
        "indexSkipped": 76,
        "indexTypesRule": 66,
        "indexUSRRule": 75,
        "indexUnitsRule": 80,
        "innerShifted": 66,
        "lateRecordAdded": 78,
        "metricsChanged": 67,
        "openShifted": 73,
        "otherChanges": 63,
        "ownBuildBackfill": 82,
        "ownBuildFailed": 74,
        "ownBuildSkipped": 67,
        "peekNested": 77,
        "peripheryClassesRule": 86,
        "peripheryFailed": 76,
        "peripheryMapRule": 71,
        "peripherySkipped": 75,
        "readerOptionChanged": 80,
        "recordAdded": 72,
        "recordColumn": 74,
        "recordGone": 59,
        "recordRefiled": 86,
        "recordRenamed": 83,
        "recordResized": 78,
        "roleChanged": 84,
        "scanFindingAdded": 83,
        "scanOutsideGit": 74,
        "testRecordAdded": 70,
        "testRecordMoved": 67,
        "treeFlipped": 98,
        "typeAdded": 68,
        "typeAddedEarlier": 84,
        "typeChanged": 74,
        "typeFamilyGone": 76,
        "typeFileChanged": 69,
        "typeGone": 91,
        "typeGoneLater": 79,
        "typeMetricsChanged": 71,
        "typeMoved": 71,
        "typeRefiled": 87
    ]
    /// How often each tree, label, held-side command and each class
    /// occurs in the thousand cases.
    static let classCounts = [
        "clean tree": 524,
        "dirty tree": 476,
        Self.compared: 3_159,
        Self.ignored: 1_352,
        Self.heldSide: 319,
        IndexCarryCase.someIgnored: 768,
        IndexCarryCase.onlyIgnored: 11,
        IndexCarryCase.severalCompared: 913,
        IndexCarryCase.stateAndKey: 440,
        IndexCarryCase.rulePair: 94,
        IndexCarryCase.heldAndAdded: 200,
        IndexCarryCase.fieldPair: 19,
        IndexCarryCase.recordAndFamily: 136,
        IndexCarryCase.familyAndType: 67,
        IndexCarryCase.typeAndFile: 151,
        IndexCarryCase.missingAndAdded: 117,
        IndexCarryCase.typePair: 4,
        IndexCarryCase.typeFilePair: 13,
        IndexCarryCase.addedTypePair: 14,
        IndexCarryCase.filePair: 35,
        IndexCarryCase.goneFilePair: 10,
        IndexCarryCase.familyPair: 9,
        IndexCarryCase.addedPair: 2,
        IndexCarryCase.heldSide: 285,
        IndexCarryCase.unheldEdited: 97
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
        rule perturbed is one option of H's, each its own check, and `Shapes.swift` declares its types in an order \
        other than their names'
        """)
    func targets() throws {
        for base in try IndexCarryBase.all() {
            let records = base.scan.report.records
            for target in IndexCarryTarget.allCases {
                #expect(records.count(where: target.matches) == 1, "\(target)")
            }
            #expect(Set(base.held.records.keys) == Set(records.map(\.key)))
            #expect(base.held.types.count == base.scan.report.types.count && base.scan.report.types.count == 4)
            let shapes = base.held.types.filter { $0.file == IndexCarryBase.shapesFile }.map(\.name)
            #expect(shapes == ["Alpha", "Hidden", "Beta"] && shapes != shapes.sorted())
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
        on each base, each perturbation changes H or S, sixteen are ignored on their own, compared ones of S each \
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
