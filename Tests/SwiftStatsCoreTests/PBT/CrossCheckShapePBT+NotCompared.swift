//
//  CrossCheckShapePBT+NotCompared.swift
//  SwiftStatsCoreTests
//
//  When the cross-check compares nothing, and what its block then says (M7b,
//  design §6.5, §6.6): a walk over everything §6.5's four reasons read, on
//  two sets of facts that have items when they are compared. Each case's
//  reason and whole text are written out below from §6.5's table, never put
//  together from parts or taken from the product.
//
//  Most of the cases are facts no scan gives. A scan since M7 always
//  stores an `index` run, and one that didn't run leaves no index rows; the
//  walk keeps or drops each condition apart from the others, so that a
//  reason read out of turn shows.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension CrossCheckShapePBT {
    /// The facts a case changes: both have items when they are compared, and
    /// keep every list the case doesn't name.
    enum RunBase: CaseIterable, Sendable {
        /// Module pairs and values, with no type edge; its one module edge
        /// is to another target.
        case imports
        /// Edges, referrers and a test target's edge, with pairs left out;
        /// its one module edge is to another package's module.
        case types

        /// The facts, compared.
        var facts: CrossCheckFacts {
            switch self {
            case .imports:
                return CrossCheckTests.importFacts(ceAll: importedModules)

            case .types:
                var merged = mergedFacts()
                merged.syntaxPairs = ["Core", "Swift"].map { module in
                    CrossCheckSamples.pair("Core", module, facts: 1, conditional: 0)
                }
                merged.moduleEdges = [
                    IndexModuleEdge(fromModule: "Ext", toModule: "Kit", kind: .dependency, references: nil, files: 1)
                ]
                return merged
            }
        }

        /// The schemas of a scan from before M7 and of one since: the two
        /// nearest the line, and two far from it.
        var schemas: (before: Int, since: Int) {
            switch self {
            case .imports:
                (firstSchema - 1, firstSchema)

            case .types:
                (1, ScanReport.currentSchemaVersion)
            }
        }

        /// A run's options with an `edges:` rule, and without one: alone and
        /// none, then after another option, and an option that speaks of the
        /// rule and doesn't start with it (§5.5).
        var options: (ruled: [String], unruled: [String]) {
            switch self {
            case .imports:
                (["edges: v1"], [])

            case .types:
                (["units: v1", "edges: v2"], ["units: v1", "references: v1, no edges: rule"])
            }
        }
    }

    /// How a case's index run went.
    enum RunForm: CaseIterable, Sendable {
        /// The report has no index run.
        case absent
        /// It failed, with a reason.
        case failed
        /// It ran.
        case ran
        /// It was skipped, with a plain scan's reason.
        case skipped
        /// It was skipped, with no reason.
        case skippedBare
    }

    /// Why a block holds nothing, as §6.5 names and prints it.
    struct StatedReason: Hashable, Sendable {
        /// The reason's name.
        let name: String
        /// Its whole text.
        let text: String
    }

    /// One case: what each of §6.5's reasons reads.
    struct RunCase: Sendable, CustomTestStringConvertible {
        /// The facts it changes.
        let base: RunBase
        /// Whether the scan is from before M7's schema.
        let predatesM7: Bool
        /// How the index run went.
        let form: RunForm
        /// Whether the index holds production types.
        let hasTypes: Bool
        /// Whether the index holds module edges.
        let hasModuleEdges: Bool
        /// Whether the run's options hold an `edges:` rule.
        let hasRule: Bool

        /// The case in words.
        var testDescription: String {
            [
                "\(base)",
                predatesM7 ? "before M7" : "since M7",
                "index \(form)",
                hasTypes ? "types" : "no types",
                hasModuleEdges ? "module edges" : "no module edges",
                hasRule ? "an edges: rule" : "no edges: rule"
            ]
            .joined(separator: ", ")
        }

        /// The case's index run.
        private var indexRun: CollectorStatus? {
            let notRequested = "not requested; scan --index runs it"
            return switch form {
            case .absent:
                nil

            case .failed:
                status(.failed, reason: "the store holds no unit of the package's targets")

            case .ran:
                status(.ran, reason: nil)

            case .skipped:
                status(.skipped, reason: notRequested)

            case .skippedBare:
                status(.skipped, reason: nil)
            }
        }

        /// The case's facts.
        var facts: CrossCheckFacts {
            var changed = base.facts
            changed.schemaVersion = predatesM7 ? base.schemas.before : base.schemas.since
            changed.indexRun = indexRun
            if hasTypes == false {
                changed.indexTypes = []
            }
            if hasModuleEdges == false {
                changed.moduleEdges = []
            }
            return changed
        }

        /// The first of §6.5's reasons that applies, in its order, with its
        /// text; nil when the sides are compared.
        var expected: StatedReason? {
            if predatesM7 {
                return StatedReason(name: "predatesM7", text: "the scan predates M7's index results")
            }
            switch form {
            case .absent:
                return StatedReason(name: "needsIndex", text: "needs index: absent")

            case .failed:
                return StatedReason(
                    name: "needsIndex",
                    text: "needs index: failed, the store holds no unit of the package's targets"
                )

            case .skipped:
                return StatedReason(
                    name: "needsIndex",
                    text: "needs index: skipped, not requested; scan --index runs it"
                )

            case .skippedBare:
                return StatedReason(name: "needsIndex", text: "needs index: skipped")

            case .ran where hasTypes == false && hasModuleEdges == false:
                return StatedReason(
                    name: "noIndexRows",
                    text: "the index holds no production type and no module edge"
                )

            case .ran where hasRule == false:
                return StatedReason(
                    name: "indexPredatesM7b",
                    text: "the index results predate M7b (no `edges:` rule)"
                )

            case .ran:
                return nil
            }
        }

        /// An index run in `state` with the case's options.
        private func status(_ state: CollectorState, reason: String?) -> CollectorStatus {
            let options = hasRule ? base.options.ruled : base.options.unruled
            return CollectorStatus(name: "index", state: state, version: nil, reason: reason, options: options)
        }
    }

    /// M7's first scan schema (design §6.5), written here.
    private static let firstSchema = 9
    /// `ceAll` of the imports' target, which its pairs give.
    private static let importedModules = 3

    /// Every case: a scan from before M7 or since, five index runs, types or
    /// none, module edges or none, and an `edges:` rule or none, 80 in all,
    /// on each of the two bases.
    static let runCases: [RunCase] = {
        let either = [true, false]
        var cases: [RunCase] = []
        for base in RunBase.allCases {
            for (predatesM7, form) in either.flatMap({ early in RunForm.allCases.map { (early, $0) } }) {
                for (hasTypes, hasModuleEdges) in either.flatMap({ types in either.map { (types, $0) } }) {
                    cases += either.map { hasRule in
                        RunCase(
                            base: base,
                            predatesM7: predatesM7,
                            form: form,
                            hasTypes: hasTypes,
                            hasModuleEdges: hasModuleEdges,
                            hasRule: hasRule
                        )
                    }
                }
            }
        }
        return cases
    }()

    /// The JSON value `value` on one line: an object's entries by key, or
    /// null, or that there is none.
    private static func entry(_ value: Any?) -> String {
        switch value {
        case nil:
            "left out"

        case let object as [String: Any]:
            object.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", ")

        default:
            value is NSNull ? "null" : "another value"
        }
    }

    /// What in `written`, the JSON of a block, isn't as §6.5 and §6.6 have
    /// it when `expected` is the reason that applies, or when none does: the
    /// reason, or null; `excluded` null and the lists empty exactly when
    /// there is one; and the two fixed lists.
    static func notComparedFailures(_ written: [String: Any], _ expected: StatedReason?) -> [String] {
        let isEmpty = expected != nil
        let found = written["notCompared"]
        let isStated = if let expected {
            found as? [String: String] == ["reason": expected.name, "text": expected.text]
        } else {
            found is NSNull
        }
        var failures = isStated ? [] : ["notCompared is \(entry(found)), not \(expected?.text ?? "null")"]
        let excluded = written["excluded"]
        if isEmpty ? excluded is NSNull == false : excluded is [String: Any] == false {
            failures.append("excluded is \(entry(excluded))")
        }
        for name in ["items", "agreements", "counts", "countsBySide"] {
            let count = (written[name] as? [Any])?.count
            if count.map({ $0 == 0 }) != isEmpty {
                failures.append("\(name) has \(count.map(String.init) ?? "no") entries")
            }
        }
        let fixed = [
            ("notProducedInM7b", CrossCheckShape.notProducedInM7b),
            ("noIndexCounterpart", CrossCheckShape.noIndexCounterpart)
        ]
        return failures + fixed.filter { written[$0.0] as? [String] != $0.1 }.map { "\($0.0) isn't its fixed list" }
    }

    /// Whether the JSON of `block` is as the design has it when `expected`
    /// is the reason that applies, or when none does.
    static func checkNotCompared(_ block: CrossCheckReport, _ expected: StatedReason?) throws -> Bool {
        checkEmpty(notComparedFailures(try CrossCheckTests.object(block), expected))
    }

    /// Invariant: the block's reason is the first of `predatesM7`,
    /// `needsIndex`, `noIndexRows` and `indexPredatesM7b` that applies, with
    /// its exact text, and then nothing else is in the block but the two
    /// fixed lists, `excluded` null; when none applies the sides are
    /// compared, and the block has items.
    /// Why it holds: `CrossCheck.make` asks `notCompared` first, which reads
    /// the four conditions in §6.5's order, and returns only the reason.
    /// Why it might not: two conditions often hold together, and read in
    /// another order give another reason; `noIndexRows` needs both lists
    /// empty, the module edges of either kind; a run's reason is written only when it has one; and an option
    /// may speak of edges without being the rule.
    /// Oracle: postconditions (§6.5's table and §6.6's words, each text
    /// written whole); shares the facts' types, the encoder and
    /// `CrossCheckShape`'s spelling of the fixed lists; planted defects:
    /// `notComparedDefectsDetected`.
    /// Tier: Strict (stop-ship).
    @Test(
        "a block compares nothing for the first reason that applies, in its exact words, and then holds only that",
        .timeLimit(PBTBudget.timeLimit),
        arguments: runCases
    )
    func notComparedFollowsTheReasonOrder(_ run: RunCase) throws {
        #expect(try Self.checkNotCompared(CrossCheck.make(run.facts), run.expected))
    }

    @Test("the walk has 160 cases, each reason in so many, and six where the sides are compared")
    func notComparedCases() {
        let reasons = Dictionary(grouping: Self.runCases) { $0.expected?.name ?? "compared" }.mapValues(\.count)

        #expect(Self.runCases.count == 160 && Set(Self.runCases.map(\.testDescription)).count == 160)
        #expect(reasons == [
            "predatesM7": 80, "needsIndex": 64, "noIndexRows": 4, "indexPredatesM7b": 6, "compared": 6
        ])
        #expect(Set(Self.runCases.compactMap(\.expected)).count == 7)
    }

    @Test("facts with every reason at once give each in turn, as the one before it is put right")
    func reasonsInTurn() throws {
        let absent = StatedReason(name: "needsIndex", text: "needs index: absent")
        let noRows = StatedReason(name: "noIndexRows", text: "the index holds no production type and no module edge")
        let noRule = StatedReason(name: "indexPredatesM7b", text: "the index results predate M7b (no `edges:` rule)")
        var facts = CrossCheckSamples.facts()
        let rows = facts.indexTypes
        facts.schemaVersion = Self.firstSchema - 1
        facts.indexRun = nil
        facts.indexTypes = []

        let early = StatedReason(name: "predatesM7", text: "the scan predates M7's index results")
        #expect(try Self.checkNotCompared(CrossCheck.make(facts), early))
        facts.schemaVersion = Self.firstSchema
        #expect(try Self.checkNotCompared(CrossCheck.make(facts), absent))
        facts.indexRun = CollectorStatus(name: "index", state: .ran, version: nil, reason: nil, options: [])
        #expect(try Self.checkNotCompared(CrossCheck.make(facts), noRows))
        facts.indexTypes = rows
        #expect(try Self.checkNotCompared(CrossCheck.make(facts), noRule))
    }

    @Test("planted defects' blocks fail the reasons' check: rows read before the run, and excluded written as zeros")
    func notComparedDefectsDetected() throws {
        let absent = CrossCheckNotCompared(reason: .needsIndex, text: "needs index: absent")
        let noRows = CrossCheckNotCompared(
            reason: .noIndexRows,
            text: "the index holds no production type and no module edge"
        )
        let expected = StatedReason(name: "needsIndex", text: "needs index: absent")
        let zeros = CrossCheckReport.Excluded(selfPairs: 0, implicitModulePairs: 0)
        let planted = [
            ("noIndexRows read before needsIndex", CrossCheckReport.notCompared(noRows)),
            ("excluded written as zeros", CrossCheckReport(
                notCompared: absent,
                agreements: [],
                excluded: zeros,
                items: []
            ))
        ]

        #expect(try Self.checkNotCompared(.notCompared(absent), expected))
        for (defect, block) in planted {
            let written = try CrossCheckTests.object(block)
            PlantedDefect.expectDetected(defect, sourceLocation: #_sourceLocation) {
                Self.checkEmpty(Self.notComparedFailures(written, expected))
            }
        }
    }
}
