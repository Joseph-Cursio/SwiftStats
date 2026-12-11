//
//  CrossCheckNotCompared.swift
//  SwiftStatsCore
//
//  Why a scan's cross-check holds no items (M7b, design §6.5), in M7's
//  order, the first that applies winning: the scan predates M7's index
//  results (defensive: `report` refuses such schemas, so only a synthetic
//  report reaches it); `index` didn't run, in the signals' wording ("needs
//  index: <state>, <reason>", `SignalEngine.leftOut`); it ran but holds no
//  production type and no module edge; or its results predate M7b, with
//  no `edges:` rule among its options (defensive: the carry refuses such
//  results). The scan JSON writes the reason by name and as printed. A
//  report with no `index` collector at all, as the syntax side's block is
//  before the scan attaches its T1 results, reads "needs index: absent".
//

/// Why the syntax and index sides weren't compared.
public struct CrossCheckNotCompared: Codable, Hashable, Sendable {
    /// The reasons, by name.
    public enum Reason: String, Sendable {
        /// `index` ran but its options hold no `edges:` rule.
        case indexPredatesM7b
        /// `index` didn't run.
        case needsIndex
        /// `index` ran but holds no production type and no module edge.
        case noIndexRows
        /// The scan predates M7's index results.
        case predatesM7
    }

    /// The text of `predatesM7`.
    static let predatesM7Text = "the scan predates M7's index results"
    /// The text of `noIndexRows`.
    static let noIndexRowsText = "the index holds no production type and no module edge"
    /// The text of `indexPredatesM7b`.
    static let indexPredatesM7bText = "the index results predate M7b (no `edges:` rule)"
    /// The reason when the report has no `index` collector run at all.
    static let indexAbsent = Self(reason: .needsIndex, text: "needs index: absent")

    /// The reason, by name.
    public let reason: Reason
    /// The reason, as printed.
    public let text: String

    /// The reason when `index` didn't run: its state and its reason, as
    /// the signals word it.
    static func needsIndex(_ run: CollectorStatus) -> Self {
        Self(reason: .needsIndex, text: "needs index: \(run.state.rawValue)" + (run.reason.map { ", \($0)" } ?? ""))
    }
}
