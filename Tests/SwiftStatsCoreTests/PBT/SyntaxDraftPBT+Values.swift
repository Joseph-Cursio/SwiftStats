//
//  SyntaxDraftPBT+Values.swift
//  SwiftStatsCoreTests
//
//  `valuesFollowTheDraftsEdges` (M7b PBT round 2, R2.3): the per-type
//  coupling values, and the per-module values and import pairs, a scan of
//  a drafted package stores are the ones `SyntaxDraftModel` reads off the
//  draft's edges and imports. Its shared check is in `+ValueChecks`, its
//  named examples in `+ValueExamples`, its planted defect meta-tests in
//  `+EdgeValueDefects`, and the census of the model's classes it fires in
//  `SyntaxDraftValueCensusTests`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension SyntaxDraftPBT {
    /// The base runs of `valuesFollowTheDraftsEdges` (design-v2 R2.3): a
    /// run costs about 14 ms. Its rarest required class, a type with two
    /// in-edge sources sharing a three-part key (two locals of one name
    /// naming it, which is where counting sources by that key goes wrong),
    /// comes in 162 of the census seed's 1,000 draws
    /// (`SyntaxDraftValueCensusTests.census`), raised from 17 for this
    /// property: a sibling local now takes the named slot of the local
    /// before it, and more locals are siblings
    /// (`SyntaxModuleGen.siblingLocalRate`). The card's 160, with
    /// its 1.5× margin, asks for a count of 125, and D14 with that margin
    /// asks ln(10⁻⁶)/ln(1 − 0.108) = 120.9, so 121 runs; unmargined, 160
    /// runs miss it with chance `(1 - 0.162)^160`, about 5.2 × 10⁻¹³ (D14
    /// asks 79). The next rarest, a test target (175), a twin declaration
    /// (180), a reference into another target (237) and a namespace target
    /// among the model's (244), clear 125 too.
    static let valueRuns = 160

    /// When a type's model in-edge sources, by full identity, outnumber
    /// them by (module, path, kind class): two locals of one name name it.
    static let modelSharedSources = "a type with two in-edge sources sharing a three-part key"
    /// When a model split decides a target is a namespace.
    static let modelNamespaceTarget = "a namespace target in the model's split"
    /// When it decides one is a protocol.
    static let modelProtocolTarget = "a protocol target in the model's split"
    /// When it decides one is concrete.
    static let modelConcreteTarget = "a concrete target in the model's split"
    /// When a test target imports a module of the package (`caTests`).
    static let modelTestImporter = "a module a test target imports"
    /// When a module's instability lies strictly between 0 and 1.
    static let modelFractionalInstability = "a module whose instability is strictly between 0 and 1"

    /// The classes `valuesFollowTheDraftsEdges` must reach: two in-edge
    /// sources sharing a three-part key, and two locals sharing a name, a
    /// local type at all (the card's); each class a split decides (§9.4's
    /// order); a reference into another target, which feeds module values
    /// and no edge; a conditional import, an import of `_Concurrency`,
    /// which `ceAll` leaves out, several targets, the dashed target, whose
    /// C99 name an import spells, and a test target; a twin, whose merged
    /// kind classes it; and a group, whose cohesion is never applicable.
    /// A test importer and a fractional instability are tallied, not
    /// required (60 and 119 of the census' 1,000, under the row).
    static let valueAntecedents = [
        modelSharedSources, SyntaxModuleDraft.testTarget, SyntaxModuleDraft.twinType,
        SyntaxModuleDraft.crossTarget, modelNamespaceTarget, SyntaxModuleDraft.sharedLocal,
        SyntaxModuleDraft.dashedTarget, modelProtocolTarget, SyntaxModuleDraft.groupType,
        SyntaxModuleDraft.conditionalImport, SyntaxModuleDraft.implicitImport, SyntaxModuleDraft.severalTargets,
        SyntaxModuleDraft.localType, modelConcreteTarget
    ]

    /// The value classes `draft`'s model falls in: read off its types'
    /// in-edge sources and splits, and its module values, which a passing
    /// run's stored values equal.
    static func modelValueLabels(of draft: SyntaxModuleDraft) -> [String] {
        let edges = SyntaxDraftModel.edges(of: draft)
        let values = SyntaxDraftModel.values(of: draft, types: SyntaxDraftModel.types(of: draft), edges: edges)
        let modules = SyntaxDraftModel.modules(of: draft).modules
        let classes = Set(values.flatMap { $0.split.targets.map(\.admitted) })
        let sources = Dictionary(grouping: edges, by: \.target).values.map { edges in
            (full: Set(edges.map(\.source)).count, threePart: Set(edges.map { threePart($0.source) }).count)
        }
        return [
            (sources.contains { $0.threePart < $0.full }, modelSharedSources),
            (classes.contains([.namespace]), modelNamespaceTarget),
            (classes.contains([.protocolTarget]), modelProtocolTarget),
            (classes.contains([.concrete]), modelConcreteTarget),
            (modules.contains { $0.caTests > 0 }, modelTestImporter),
            (modules.contains { ($0.instability ?? 0) > 0 && ($0.instability ?? 1) < 1 }, modelFractionalInstability)
        ].filter(\.0).map(\.1)
    }

    /// `key` with its `localTo` left out: (module, path, kind class).
    static func threePart(_ key: SyntaxDraftModel.Key) -> SyntaxDraftModel.Key {
        SyntaxDraftModel.Key(module: key.module, typePath: key.typePath, kindClass: key.kindClass, localTo: nil)
    }

    /// Invariant: each syntax type a scan of a drafted package stores has
    /// the `ceTotal`, the `ce` split, the `caWithinModule` and the LCOM4
    /// clause `SyntaxDraftModel.values(of:)` gives it, and each stored
    /// edge a target class the model admits; the stored import pairs, in
    /// their stored order, are `SyntaxDraftModel.modules(of:)`'s, every
    /// field; every target has the model's module values (`instability`
    /// by bit pattern); and no extension is stored unresolved.
    /// Why it holds: Spec §2.2–§2.6 (keys, members, stored properties,
    /// every clause read), §9.3 (LCOM4 null for enums, protocols and
    /// groups, first reason wins, never 0), §9.4 (`ce` and its split, in
    /// order), §9.5 (`caWithinModule`), §10.1 (import facts and their
    /// conditions), §10.2 (module values; `ceAll` leaves out itself,
    /// `Swift`, `_Concurrency` and `_StringProcessing`) and §10.3; M7b
    /// design §1.2, §1.3, §2.3 (`ce*`, `caWithinModule`, LCOM4 and its
    /// reasons), §2.4 (`ceTotal` = stored out-edges, `caWithinModule` =
    /// distinct stored in-edge sources), §2.5 (module values, import
    /// pairs and their order), §3.5 (sources by full identity) and §3.6.
    /// Why it might not: a `localTo` is SwiftStats' function key, so a
    /// local is matched to the model's by target, path, file and line, as
    /// R2.1 matches it; a split, a struct's or a class's LCOM4 and a
    /// module's `importPairs` are what the cited sections leave open, so
    /// they are admitted sets, presence only or Hall's condition on the
    /// counts, not exact values; texts are compared by Unicode scalars;
    /// drafts reach no `@_exported` import, no self-import and no
    /// unresolved extension, and a merged enum declared as another kind,
    /// or one holding the `Shadow`'s use, is rare (the model's self-tests
    /// cover those classes, `SyntaxDraftEnumContentTests`).
    /// Oracle: reference (`SyntaxDraftModel`'s values and modules, written
    /// from the Spec and the design by authors who read none of the
    /// builder, join, identity or module mapper code, but for the modules'
    /// one `_Concurrency` import fact, transcribed from Spec §10.1 by this
    /// property's implementer, who had read the module mapper; brought up
    /// on 16,000 drafts each, check 0.1, and on 10,080 of the domain
    /// widened for this property, an `_Concurrency` import and sibling
    /// locals naming one slot); shares: the Spec's and the design's words,
    /// `NFC.normalized` (pinned by `NFCTests`) through the model's orders,
    /// and the model's edges, which R2.2 checks; planted defects: `ceAll`
    /// keeping `_Concurrency` (meta-test), conditional facts counted as
    /// plain (meta-test), `caWithinModule` taken from `ceTotal`
    /// (meta-test) or from the type before, and in-edge sources counted
    /// by three-part key.
    /// Tier: Strict (stop-ship).
    @Test(
        "the stored coupling values, module values and import pairs are the draft model's",
        .timeLimit(PBTBudget.timeLimit)
    )
    func valuesFollowTheDraftsEdges() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.valueRuns), input: SyntaxModuleGen.drafted) { draft in
            PBTTrace.note(draft)
            draft.labels.forEach(tally.fire)
            Self.modelValueLabels(of: draft).forEach(tally.fire)
            guard let made = try? CouplingPackage(draft) else {
                Issue.record("the drafted package couldn't be written")
                return
            }
            defer { made.remove() }
            let measured = PackageScanner.measure(
                made.targets,
                root: made.root,
                configuration: Self.configuration,
                moduleNames: made.names,
                platformTable: Self.table
            )
            let coupling = measured.coupling
            if Self.checkValues(of: draft, report: coupling.report, moduleValues: coupling.moduleValues) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.valueAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
