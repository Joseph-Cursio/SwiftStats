//
//  CrossCheckFactsGen+Run.swift
//  SwiftStatsCoreTests
//
//  `CrossCheckFactsGen`'s facts with a decision about the index run (M7b,
//  design §6.5), for properties of the whole block: three draws in four
//  ran, and each of the others gives one reason the two sides aren't
//  compared. `drawn` itself doesn't change, so its census holds.
//
//  Only what the condition is about changes, so nothing else keeps the block
//  from being compared. Each draw that isn't `ran` is then synthetic, facts
//  no scan gives, and what holds only there doesn't hold of a scan:
//  - A run that is absent, skipped or failed, or from before M7, leaves a
//    scan no index rows. These keep the drawn ones.
//  - A scan since M7 always stores an `index` run, so it has none absent.
//  - A failed run always stores its reason. This one has none, so that the
//    text without a reason is drawn too.
//  - Results from before M7b have no type edges and no system modules. These
//    keep the drawn ones, since the run's options decide, not the lists.
//  - A run without rows loses every list the index fills, system modules
//    too. A scan's index lists `Swift` for each target it read.
//
//  The labels read the decision and the reference's items, never the
//  product's block. An item counts only in a draw that ran, so each label
//  is rarer here than in `CrossCheckFactsGenTests`' census of `drawn`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckFactsGen {
    /// How the facts' index run went.
    enum IndexRun: String, CaseIterable, Sendable {
        /// It ran with M7b's rule: the sides are compared.
        case ran
        /// The report has no index run.
        case absent
        /// It was skipped, with the reason a plain scan gives.
        case skipped
        /// It failed, and no reason is stored, though a scan stores one.
        case failed
        /// It ran and holds no production type and no module edge.
        case noIndexRows
        /// It ran without an `edges:` rule; the lists that rule gives stay.
        case indexPredatesM7b
        /// The scan is from before M7's schema.
        case predatesM7

        /// Design §6.5's reason that applies, nil when the sides are
        /// compared.
        var reason: CrossCheckNotCompared.Reason? {
            switch self {
            case .ran:
                nil
            case .absent, .skipped, .failed:
                .needsIndex
            case .noIndexRows:
                .noIndexRows
            case .indexPredatesM7b:
                .indexPredatesM7b
            case .predatesM7:
                .predatesM7
            }
        }

        /// `facts`, whose index ran, with this run instead.
        func applied(to facts: CrossCheckFacts) -> CrossCheckFacts {
            var changed = facts
            switch self {
            case .ran:
                break
            case .absent:
                changed.indexRun = nil
            case .skipped:
                changed.indexRun = status(.skipped, reason: BuildAdapter.notRequestedReason)
            case .failed:
                changed.indexRun = status(.failed, reason: nil)
            case .noIndexRows:
                changed.indexTypes = []
                changed.typeEdges = []
                changed.moduleEdges = []
                changed.systemModules = []
            case .indexPredatesM7b:
                changed.indexRun = status(.ran, reason: nil)
            case .predatesM7:
                changed.schemaVersion = SignalRequirement.firstM7Schema - 1
            }
            return changed
        }

        /// The `index` collector's run in `state`, with no options.
        private func status(_ state: CollectorState, reason: String?) -> CollectorStatus {
            CollectorStatus(name: IndexAdapter.name, state: state, version: nil, reason: reason, options: [])
        }
    }

    /// One draw of the facts with an index run.
    struct RunDraw: Sendable, CustomTestStringConvertible {
        /// The facts drawn, whose index ran.
        let drawn: Drawn
        /// The index run.
        let run: IndexRun
        /// The product's facts under that run.
        let facts: CrossCheckFacts

        /// The run, then the facts as drawn.
        var testDescription: String {
            "index run \(run.rawValue)\n\(drawn.testDescription)"
        }

        /// `drawn` under `run`.
        init(drawn: Drawn, run: IndexRun) {
            self.drawn = drawn
            self.run = run
            facts = run.applied(to: drawn.facts)
        }
    }

    /// How many draws ran for each one that compares nothing.
    static let ranWeight = 3
    /// The index runs: each one that compares nothing once, and the one that
    /// ran `ranWeight` times as often as all of them.
    static let indexRuns = Array(repeating: IndexRun.ran, count: ranWeight * (IndexRun.allCases.count - 1))
        + IndexRun.allCases.filter { $0 != .ran }
    /// The facts, with an index run.
    static let withRun = zip(drawn, Pick.element(of: indexRuns)).map { drawn, run in
        RunDraw(drawn: drawn, run: run)
    }

    /// The label of a draw whose sides aren't compared.
    static let notComparedBlock = "a notCompared block"
    /// The label of each family and side with items, the module values' none.
    static let sidedItems = CrossCheckReference.Family.allCases.flatMap { family in
        sides(of: family).map { sidedItem(family, $0) }
    }
    /// What 200 runs must reach (design D14 with a margin of a half: 101 of
    /// 1,000 draws): a block that isn't compared, and an item of each family
    /// and side.
    static let runLabels = [notComparedBlock] + sidedItems

    /// The sides `family`'s items are on.
    private static func sides(of family: CrossCheckReference.Family) -> [CrossCheckReference.Side?] {
        switch family {
        case .modulePairs, .edges, .referrers, .cycles:
            [.index, .syntax]
        case .moduleValues:
            [nil]
        case .testModules:
            [.syntax]
        }
    }

    /// The label of an item of `family` on `side`.
    private static func sidedItem(_ family: CrossCheckReference.Family, _ side: CrossCheckReference.Side?) -> String {
        "a \(family.rawValue) item on \(side.map { "the \($0.rawValue) side" } ?? "no side")"
    }

    /// The label of a draw whose index run is `run`.
    static func runLabel(_ run: IndexRun) -> String {
        "index run \(run.rawValue)"
    }

    /// What `draw` reaches: its index run, and a block not compared or each
    /// family and side the reference gives an item, and a container's
    /// referrer, which has fields of its own (§6.6).
    static func labels(of draw: RunDraw) -> Set<String> {
        guard draw.run == .ran else {
            return [runLabel(draw.run), notComparedBlock]
        }
        let items = CrossCheckReference.items(of: draw.drawn.reference)
        let container = hasContainerReferrer(items) ? [containerRow] : []
        return Set(items.map { sidedItem($0.family, $0.side) } + [runLabel(.ran)] + container)
    }
}
