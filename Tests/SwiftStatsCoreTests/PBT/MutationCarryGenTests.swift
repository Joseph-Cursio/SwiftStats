import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What M2's mutation carry model draws (design §5.1, D14): the catalogue
/// over its bases, each perturbation changing H or S, each compared
/// perturbation of a record or file of S's its own, each held-side command
/// making ignored exactly what S does to the record or file it empties,
/// and ignoring closed (what a set's carry ignores has no effect alone),
/// and, from a fixed seed, how often a case holds each perturbation, each
/// label, the held-side commands, each tree and each class the property
/// tallies. The counts hold under this engine's generator code and this
/// standard library; a change to either, or to the catalogue or
/// `CarryGen`'s ranges, redraws them.
@Suite("Mutation carry catalogue")
struct MutationCarryGenTests {
    /// The cases the meta-test draws: design D14's thousand.
    static let draws = 1_000
    /// What the meta-test counts for a compared perturbation.
    static let compared = "compared"
    /// What it counts for an ignored one.
    static let ignored = "ignored"
    /// What it counts for a held-side command.
    static let heldSide = "held-side"
    /// How many perturbations the carry ignores on their own.
    static let ignoredAlone = 12
    /// How often each perturbation occurs in the thousand cases.
    static let perturbationCounts = [
        "cafeChanged": 138,
        "caffChanged": 122,
        "columnsMoved": 129,
        "droppedFileScanned": 138,
        "excludedRowRemoved": 126,
        "fileChanged": 130,
        "fileUnscanned": 148,
        "heldOutsideGit": 148,
        "largeRowsRemoved": 147,
        "lateRecordAdded": 148,
        "latinScanned": 131,
        "mapRuleChanged": 146,
        "otherChanges": 150,
        "otherOptionChanged": 132,
        "ownRunBackfill": 129,
        "ownRunFailed": 140,
        "ownRunSkipped": 138,
        "recordAdded": 149,
        "recordGone": 139,
        "recordGrown": 126,
        "recordMoved": 134,
        "recordRefiled": 131,
        "recordRenamed": 133,
        "recordResized": 140,
        "roleChanged": 132,
        "scanOutsideGit": 118,
        "secretRowRemoved": 143,
        "testRecordAdded": 142,
        "treeFlipped": 126,
        "typedFileChanged": 152,
        "unlinkedFileChanged": 130,
        "unnamedMoved": 140,
        "unparsedScanned": 136
    ]
    /// How often each tree, label, held-side command and each class
    /// occurs in the thousand cases.
    static let classCounts = [
        "clean tree": 524,
        "dirty tree": 476,
        Self.compared: 2_824,
        Self.ignored: 1_687,
        Self.heldSide: 416,
        MutationCarryCase.someIgnored: 870,
        MutationCarryCase.onlyIgnored: 18,
        MutationCarryCase.severalCompared: 868,
        MutationCarryCase.stateAndKey: 498,
        MutationCarryCase.heldAndAdded: 280,
        MutationCarryCase.recordAndFile: 470,
        MutationCarryCase.fileAndUnparsed: 116,
        MutationCarryCase.nfcPair: 18,
        MutationCarryCase.unparsedPair: 12,
        MutationCarryCase.addedPair: 21,
        MutationCarryCase.heldSide: 363,
        MutationCarryCase.unheldEdited: 53
    ]
    /// The S-side perturbation each held-side command makes ignored.
    static let emptied: [CarryGen.MutationPerturbation: CarryGen.MutationPerturbation] = [
        .excludedRowRemoved: .unparsedScanned,
        .largeRowsRemoved: .recordMoved,
        .secretRowRemoved: .fileChanged
    ]

    @Test("""
        on each base, every target is one record, H's spans are exactly the production records', the base carries, \
        a mutant names exactly the targets the catalogue says, and S lists `Limits.swift`, whose one mutant is placed \
        in its type, and `Unlinked.swift`, whose one mutant is unmapped as its file changed
        """)
    func targets() throws {
        let unnamed: Set<MutationCarryTarget> = [.addsAndDoubles, .counterInit, .unlinked]
        for base in try MutationCarryBase.all() {
            let records = base.scan.report.records
            for target in MutationCarryTarget.allCases {
                #expect(records.count(where: target.matches) == 1, "\(target)")
                let named = base.held.results.report.mutants.contains { $0.place == .record && $0.owner == target.key }
                #expect(named == (unnamed.contains(target) == false), "\(target)")
            }
            let production = Set(records.filter { $0.role == .production }.map(\.key))
            #expect(Set(base.held.spans.keys) == production)
            let scan = base.scan
            #expect(MutationCarry.refusal(of: base.held, onto: scan) == nil)
            #expect(base.held.warnings == [MutationCarryBase.mappingWarning])
            #expect(scan.report.files.contains { Array($0.path.utf8) == Array(MutationCarryBase.precomposed.utf8) })
            let decomposed = Array(MutationCarryBase.decomposed.utf8)
            #expect(base.held.results.report.mutants.contains { Array($0.path.utf8) == decomposed })
            let typed = base.held.results.report.mutants.filter { $0.path == MutationCarryBase.typed }
            #expect(typed.map(\.place) == [.type] && typed.map(\.owner) == [MutationCarryBase.typedOwner])
            #expect(scan.report.files.contains { $0.path == MutationCarryBase.typed })
            let unlinked = base.held.results.report.mutants.filter { $0.path == CarryGen.unlinkedFile }
            #expect(unlinked.map(\.place) == [.unmapped] && unlinked.map(\.reason) == [MutationMapper.fileChanged])
            #expect(scan.report.files.contains { $0.path == CarryGen.unlinkedFile })
        }
    }

    @Test("""
        on each base, each perturbation changes H or S, twelve are ignored on their own, compared ones of a record \
        or file of S's each have their own, each held-side command makes one S-side perturbation ignored, and the \
        added and renamed keys are new, one added key before every key a mutant names and the other after every key
        """)
    func catalogue() throws {
        let catalogue = CarryGen.MutationPerturbation.allCases
        for base in try MutationCarryBase.all() {
            for perturbation in catalogue {
                let perturbed = base.applying([perturbation])
                let changed = MutationCarryBase.same(perturbed.held, base.held) == false || perturbed.scan != base.scan
                #expect(changed, "\(perturbation)")
            }
            let alone = catalogue.filter { $0.effects(in: base, among: [$0]).isEmpty == false }
            let targets = alone.compactMap(\.target)
            let files = alone.compactMap(\.file)
            #expect(Set(targets).count == targets.count && Set(files).count == files.count)
            #expect(catalogue.count - alone.count == Self.ignoredAlone)
            for (command, edit) in Self.emptied {
                #expect(command.isHeldSide && edit.effects(in: base, among: [edit]).isEmpty == false)
                #expect(edit.effects(in: base, among: [edit, command]).isEmpty, "\(command)")
                let others = catalogue.filter { $0 != edit && $0 != command }
                let flipped = others.filter { other in
                    other.effects(in: base, among: [other]) != other.effects(in: base, among: [other, command])
                }
                #expect(flipped.isEmpty, "\(command): \(flipped)")
            }
            let named = Set(base.held.results.report.mutants.filter { $0.place == .record }.compactMap(\.owner))
            #expect(named.allSatisfy { CarryGen.mutationAddedKey < $0 })
            #expect(base.held.spans[CarryGen.mutationAddedKey] == nil)
            #expect(base.held.spans.keys.allSatisfy { $0 < CarryGen.mutationLateKey })
            let renamed = CarryGen.renamed(MutationCarryTarget.describeInt.key)
            #expect(renamed != MutationCarryTarget.describeInt.key && base.held.spans[renamed] == nil)
        }
    }

    @Test("""
        on each base, the perturbations a pair's carry ignores have no effect together, and the walk reaches H \
        holding no mutant in what S edits in six pairs, each carrying
        """)
    func ignoringIsClosed() throws {
        let catalogue = CarryGen.MutationPerturbation.allCases
        for base in try MutationCarryBase.all() {
            var unheld: [String] = []
            for first in catalogue.indices {
                for indices in CarryGen.walk(count: catalogue.count, first: first) {
                    let input = MutationCarryCase(tree: base.tree, perturbations: indices.map { catalogue[$0] })
                    let carried = MutationCarryCase(tree: base.tree, perturbations: input.ignored(in: base))
                    #expect(carried.effects(in: base).isEmpty, "\(input.testDescription)")
                    if input.labels(in: base).contains(MutationCarryCase.unheldEdited) {
                        unheld.append(input.testDescription)
                        #expect(input.effects(in: base).isEmpty, "\(input.testDescription)")
                    }
                }
            }
            #expect(unheld.count == 6, "\(unheld)")
        }
    }

    @Test("""
        a thousand cases reach each perturbation, label, held-side command, tree and class of the mutation carry \
        model an exact number of times
        """)
    func classes() throws {
        let bases = try MutationCarryBase.all()
        var random = Xoshiro(seed: (1, 2, 3, 4))
        var perturbations: [String: Int] = [:]
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let input = try CarryGen.mutationCases.run(using: &random, limit: 1)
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
