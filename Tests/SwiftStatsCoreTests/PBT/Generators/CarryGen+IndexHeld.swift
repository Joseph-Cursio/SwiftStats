//
//  CarryGen+IndexHeld.swift
//  SwiftStatsCoreTests
//
//  The index carry's held-side commands on the store (design §5.1): what
//  becomes of H's stored rows before the rescan is saved. The pure carry
//  can't see a failed build, a type-check total's row removed (the
//  missing-totals carry of M7) or a row the store can't read, so
//  `IndexCarryPBT.heldSideCommands` saves H, runs a command's SQL and
//  saves S through the store; the index failed with its rows gone is also
//  the catalogue's `indexFailed`, which the walk checks the store reads
//  back as the model edits it.
//

@testable import SwiftStatsCore
import Testing

extension CarryGen {
    /// A held-side command on the store: what becomes of H's stored rows
    /// before the rescan is saved.
    enum IndexHeldCommand: CaseIterable, Sendable, CustomTestStringConvertible {
        /// H's build is recorded as failed.
        case collectorFailed
        /// H's index run is recorded as failed, its rows gone.
        case indexFailed
        /// Nothing: H is stored as it was saved.
        case intact
        /// One of H's index unit rows names no class, so its results can't
        /// be read.
        case readFailed
        /// H's type-check total of the project's production part is
        /// removed.
        case totalRemoved

        /// The command's name.
        var testDescription: String {
            "\(self)"
        }

        /// The SQL that carries the command out on snapshot `id`; nil for
        /// `intact`.
        func statement(id: Int64) -> String? {
            let mine = "WHERE snapshotId = \(id)"
            switch self {
            case .collectorFailed:
                return "UPDATE collectorRun SET state = 'failed' \(mine) AND name = '\(BuildAdapter.name)'"

            case .indexFailed:
                return "UPDATE collectorRun SET state = 'failed', reason = '\(IndexCarryBase.noStore)' \(mine) "
                    + "AND name = '\(IndexAdapter.name)'; DELETE FROM indexScan \(mine)"

            case .intact:
                return nil

            case .readFailed:
                return "UPDATE indexUnit SET class = 'gone' \(mine)"

            case .totalRemoved:
                return "DELETE FROM rollupMetric \(mine) AND metric = '\(TypeCheckTotals.metric)' "
                    + "AND scope = 'project' AND name = 'production'"
            }
        }
    }
}
