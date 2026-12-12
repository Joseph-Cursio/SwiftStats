//
//  SyntaxPathsPBT+Reduction.swift
//  SwiftStatsCoreTests
//
//  The reduction property of the syntax walk's paths (M7b PBT round 2,
//  PR 1, R2.5): over small drafted packages (`SyntaxModuleGen.drafted`),
//  the walk a scan runs, each target's whole analysis reduced as it is
//  handed over (`SyntaxReduction.reduce`) and the parts merged once the
//  walk ends (`finish`), gives what one join and one build over the whole
//  walk give, every analysis kept (`keepsAnalyses: true`). A case may leave
//  its last target out of the walk, or the last file of its first walked
//  target, their records kept; may describe `Beta` with `Alpha`'s C99 name,
//  a clash design §1.2 warns of, under which two targets' extension groups
//  map to one identity and the second isn't stored (design §3.6, the
//  `taken` identities threaded from part to part); and may hand the
//  records over in reverse. Its subject, oracle and shared check are in
//  `+ReductionChecks`, its named examples in `+ReductionExamples`, its
//  planted defect meta-test in `+Defects`, and the census of its cases in
//  `SyntaxPathsCensusTests`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension SyntaxPathsPBT {
    /// A drafted package and what its walk leaves out, its C99 names and
    /// its records' order.
    struct ReductionCase: Sendable, CustomTestStringConvertible {
        /// The package.
        let draft: SyntaxModuleDraft
        /// Whether its last target is left out of the walk, its records
        /// kept.
        let leavesTarget: Bool
        /// Whether the last file of its first walked target is left out
        /// of the walk, its records kept.
        let leavesFile: Bool
        /// Whether `Beta`, when held, is described with `Alpha`'s C99 name.
        let clashes: Bool
        /// Whether the records are handed over in reverse.
        let reversesRecords: Bool

        /// The target left out of the walk, by place.
        var unwalkedTarget: Int? {
            leavesTarget ? draft.targetCount - 1 : nil
        }

        /// The targets walked, by place.
        var walkedTargets: [Int] {
            (0..<draft.targetCount).filter { $0 != unwalkedTarget }
        }

        /// The file left out of the walk: its target's place and its name.
        var unwalkedFile: (target: Int, name: String)? {
            guard leavesFile, let first = walkedTargets.first, let name = draft.fileNames(of: first).last else {
                return nil
            }
            return (first, name)
        }

        /// Whether `Beta` is held and described with `Alpha`'s C99 name.
        var clashing: Bool {
            clashes && draft.targetCount > 1
        }

        /// The package's targets as described: the draft's, `Beta` with
        /// `Alpha`'s C99 name when clashing.
        var described: [DescribedTarget] {
            draft.describedTargets.enumerated().map { place, target in
                guard clashing, place == SyntaxPathsPBT.clashingPlace else {
                    return target
                }
                return DescribedTarget(
                    name: target.name,
                    type: target.type,
                    moduleType: target.moduleType,
                    path: target.path,
                    sources: target.sources,
                    c99name: SyntaxModuleDraft.c99Names[0]
                )
            }
        }

        /// The package's files, by target name: the draft's, and, when
        /// clashing, `clashExtension` after the first file of `Alpha` and
        /// of `Beta`.
        var files: [String: [(name: String, source: String)]] {
            var drafted = draft.files
            guard clashing else {
                return drafted
            }
            for place in SyntaxPathsPBT.clashingPlaces {
                let name = SyntaxModuleDraft.targetNames[place]
                if var texts = drafted[name], let first = texts.first {
                    texts[0] = (name: first.name, source: first.source + SyntaxPathsPBT.clashExtension)
                    drafted[name] = texts
                }
            }
            return drafted
        }

        /// What the walk leaves out, the clash and the order, then the
        /// package's files.
        var testDescription: String {
            let names = SyntaxModuleDraft.targetNames
            let target = unwalkedTarget.map { names[$0] } ?? "none"
            let file = unwalkedFile.map { "\(names[$0.target])/\($0.name)" } ?? "none"
            let texts = files
            let listed = texts.keys.sorted().flatMap { name in
                (texts[name] ?? []).map { "// \(name)/\($0.name)\n\($0.source)" }
            }
            let heading = "// unwalked target: \(target); unwalked file: \(file); "
                + "Beta named Alpha: \(clashing); records reversed: \(reversesRecords)"
            return ([heading] + listed).joined(separator: "\n")
        }
    }

    /// The place of the target a clash describes with `Alpha`'s C99 name.
    static let clashingPlace = 1
    /// The places of the two targets a clash gives one C99 name: `Alpha`
    /// and `Beta`.
    static let clashingPlaces = [0, clashingPlace]
    /// What a clash adds after the first file of `Alpha` and of `Beta`: an
    /// extension group of `Array` whose method is a record its fact joins,
    /// so both targets give the group identity `Alpha.Array` (design §3.6;
    /// without it, the drafts' own groups did so in none of the census'
    /// clashing cases).
    static let clashExtension = "\nextension Array {\n    func clash() {}\n}\n"
    /// How often a case leaves its last target out of the walk.
    static let leavesTargetRate: Float = 0.4
    /// How often a case leaves its first walked target's last file out of
    /// the walk.
    static let leavesFileRate: Float = 0.4
    /// How often a case describes `Beta` with `Alpha`'s C99 name.
    static let clashRate: Float = 0.5
    /// How often a case hands its records over in reverse.
    static let reversedRate: Float = 0.5

    /// The cases: a draft, then its four decisions.
    static let reductionCases = zip(
        SyntaxModuleGen.drafted,
        Gen.bool(leavesTargetRate),
        Gen.bool(leavesFileRate),
        Gen.bool(clashRate),
        Gen.bool(reversedRate)
    ).map { draft, leavesTarget, leavesFile, clashes, reverses in
        ReductionCase(
            draft: draft,
            leavesTarget: leavesTarget,
            leavesFile: leavesFile,
            clashes: clashes,
            reversesRecords: reverses
        )
    }

    /// When two or more targets are walked, so there are several parts.
    static let severalWalked = "several targets walked"
    /// When the target left out of the walk holds a function, so the
    /// records of no walked target are joined to nothing and warned of.
    static let unwalkedRecords = "an unwalked target holding a function"
    /// When the file left out of the walk holds a function, so a walked
    /// target's part holds a record of no walked file, and warns of it.
    static let strayRecords = "an unwalked file of a walked target holding a function"
    /// When `Alpha` and `Beta`, of one C99 name, are both walked and both
    /// extend one type in walked files: two parts give one group identity.
    static let sharedIdentity = "two walked targets of one C99 name extending one type"
    /// When the records are handed over in reverse and two parts, walked
    /// targets or the records of no walked target, hold a function.
    static let reversedParts = "records of two parts handed over in reverse"

    /// The classes `reducedWalkIsTheWholeWalk` must reach: several targets
    /// walked (the card's "several targets"), the records of an unwalked
    /// target and of an unwalked file, two targets sharing an identity
    /// (where `taken` must pass from part to part), and records of two
    /// parts out of walk order (where each record must go back to its
    /// place).
    static let reductionAntecedents = [
        sharedIdentity, strayRecords, unwalkedRecords, reversedParts, severalWalked
    ]

    /// The base runs of `reducedWalkIsTheWholeWalk` (design-v2 R2.5): a
    /// run measures a drafted package and walks it twice, about 17 ms.
    /// `SyntaxPathsCensusTests` pins every count below, out of its 1,000
    /// cases. The card's 100 runs, with its 1.5× margin, ask for a count of
    /// 194, and every required class clears it: an unwalked file holding a
    /// function, the rarest, 195; two walked targets of one C99 name
    /// extending one type 236; records of two parts handed over in reverse
    /// 271; an unwalked target holding a function 296; several targets
    /// walked 544 (the card's "several targets", counted here among walked
    /// targets). D14 with the margin asks for
    /// ln(10⁻⁶)/ln(1 − 0.195/1.5) = 99.2 runs for the rarest, so 100 stand;
    /// unmargined, 100 runs miss it with chance `(1 - 0.195)^100`, about
    /// 3.8 × 10⁻¹⁰ (D14 asks 64).
    static let reductionRuns = 100

    /// The types `extension <Name> {` heads extend in `texts`: the
    /// platform and external types the drafts' groups extend.
    static func extendedTypes(in texts: [String]) -> Set<String> {
        let extended = SyntaxModuleDraft.groupTypes + [SyntaxModuleDraft.externalName]
        return Set(extended.filter { name in texts.contains { $0.contains("extension \(name) {") } })
    }

    /// Whether some text of `texts` declares a function with a body, one
    /// a record is made for: a line where `func ` is followed by `{`. A
    /// protocol's requirement (`func sig0(_ value: A1)`) has no body, and
    /// `FunctionCollector` makes no record of it.
    static func holdsFunction(_ texts: [String]) -> Bool {
        texts.contains { text in
            text.split(separator: "\n").contains { line in
                line.range(of: "func ").map { line[$0.upperBound...].contains("{") } ?? false
            }
        }
    }

    /// The texts of target `target`'s files in `files`, the file
    /// `reductionCase` leaves out of the walk left out when `walkedOnly`.
    static func texts(
        of target: Int,
        in files: [String: [(name: String, source: String)]],
        reductionCase: ReductionCase,
        walkedOnly: Bool
    ) -> [String] {
        let left = reductionCase.unwalkedFile
        return (files[SyntaxModuleDraft.targetNames[target]] ?? [])
            .filter { file in walkedOnly == false || left?.target != target || left?.name != file.name }
            .map(\.source)
    }

    /// The classes `reductionCase` falls in: its draft's, and this
    /// property's own, read from its decisions and its files' text.
    static func reductionLabels(of reductionCase: ReductionCase) -> [String] {
        let files = reductionCase.files
        let walked = reductionCase.walkedTargets
        let all = { (target: Int) in texts(of: target, in: files, reductionCase: reductionCase, walkedOnly: false) }
        let unwalked = reductionCase.unwalkedTarget.map { holdsFunction(all($0)) } ?? false
        let stray = reductionCase.unwalkedFile.map { left in
            holdsFunction((files[SyntaxModuleDraft.targetNames[left.target]] ?? [])
                .filter { $0.name == left.name }
                .map(\.source))
        } ?? false
        let extended = { (target: Int) in
            extendedTypes(in: texts(of: target, in: files, reductionCase: reductionCase, walkedOnly: true))
        }
        let shared = reductionCase.clashing && walked.contains(clashingPlace)
            && extended(0).isDisjoint(with: extended(clashingPlace)) == false
        let parts = walked.filter { holdsFunction(all($0)) }.count + (unwalked ? 1 : 0)
        var labels = reductionCase.draft.labels
        let checks: [(Bool, String)] = [
            (walked.count > 1, severalWalked),
            (unwalked, unwalkedRecords),
            (stray, strayRecords),
            (shared, sharedIdentity),
            (reductionCase.reversesRecords && parts > 1, reversedParts)
        ]
        labels += checks.filter(\.0).map(\.1)
        return labels
    }

    /// Invariant: the walk a scan runs over a drafted package, each
    /// target's whole analysis reduced by `SyntaxReduction` as it is handed
    /// over and the parts merged by `finish`, gives the records (in their
    /// given order, each with its complexity, coupling and match), the
    /// join's warnings, the `syntaxCoupling` block (by its JSON bytes), the
    /// module values and the builder's warnings that one join and one
    /// build over the same walk, every analysis kept, give, the records of
    /// an unwalked target and of an unwalked file included.
    /// Why it holds: M7b design §1.3 item 4 (each target reduced before the
    /// next is walked, releasing what the scan doesn't store), §2.3–§2.5
    /// and §3 (types, edges and cycles never cross a target; every list
    /// sorted by stated keys), §3.6 (a second type of one identity isn't
    /// stored, across targets too) and §3.7 (a record joined to nothing
    /// warns).
    /// Why it might not: a walked file's records all join in drafts, so
    /// the join warns only of the records the case leaves unwalked; drafts
    /// reach no module pass that reorders its records and no clash but
    /// `Beta`'s with `Alpha`; drafts hold no file that opens with a byte
    /// order mark, so the reduction's handing each target's parsed files
    /// to its part (whose marks the join counts in line 1's columns) is
    /// the Coupling fixture example's to check (its `Bom.swift`), not the
    /// law's; and the builder is shared by both sides (`build` merges
    /// per-target parts too), so a defect in `SyntaxCouplingBuilder.part`
    /// or `merged` passes here (its last part's warnings dropped fails
    /// only `clashStoresASharedGroupOnce`'s own expectation) and is
    /// R2.1–R2.3's to find.
    /// Oracle: a second product path (one `SyntaxRecordJoin.join` and one
    /// `SyntaxCouplingBuilder.build` over the walk that keeps every
    /// analysis); shares: the walk, the join's and the builder's code, and
    /// the inputs, which come from `PackageScanner.measure`, itself a
    /// reduced walk, with the records' scores and coupling cleared; it
    /// doesn't share the `SyntaxReduction` under test, its per-target
    /// slicing, its `taken` threading or its merge of the records of no
    /// walked target; planted defects: `taken` not threaded between parts,
    /// the reduction's merge dropping its last part's warnings
    /// (meta-test), the records of no walked target dropped, each target's
    /// records placed in part order, every part's matches naming the first
    /// target, `SyntaxRecordJoin.merged` dropping its last part's warnings.
    /// Tier: Strict (stop-ship).
    @Test(
        "the reduced walk's records, warnings, block and module values are one join and one build's",
        .timeLimit(PBTBudget.timeLimit)
    )
    func reducedWalkIsTheWholeWalk() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.reductionRuns), input: Self.reductionCases) { reductionCase in
            PBTTrace.note(reductionCase)
            Self.reductionLabels(of: reductionCase).forEach(tally.fire)
            guard let inputs = Self.reductionInputs(of: reductionCase) else {
                Issue.record("the drafted package couldn't be written")
                return
            }
            let reduced = Self.reducedWalk(inputs)
            if Self.checkReduction(reduced, against: Self.wholeWalk(inputs)) == false {
                PBTTrace.firstFailure(reductionCase, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.reductionAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
