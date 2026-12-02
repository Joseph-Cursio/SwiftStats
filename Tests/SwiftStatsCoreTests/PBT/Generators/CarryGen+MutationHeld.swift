//
//  CarryGen+MutationHeld.swift
//  SwiftStatsCoreTests
//
//  The mutation carry's held-side commands on the store (design §5.1):
//  what becomes of H's stored rows before the rescan is saved. The pure
//  carry can't see a failed run, a missing scan row or a row the store
//  can't read, so `MutationCarryPBT.heldSideCommands` saves H, runs a
//  command's SQL and saves S through the store; removing a record's mutant
//  rows is also the catalogue's `largeRowsRemoved`, which the walk checks
//  the store reads back as the model edits it.
//

@testable import SwiftStatsCore
import Testing

extension CarryGen {
    /// A held-side command on the store: what becomes of H's stored rows
    /// before the rescan is saved.
    enum MutationHeldCommand: CaseIterable, Sendable, CustomTestStringConvertible {
        /// H's SwiftMutator run is recorded as failed.
        case collectorFailed
        /// Nothing: H is stored as it was saved.
        case intact
        /// One of H's mutant rows names no place, so its results can't be
        /// read.
        case readFailed
        /// H's mutant rows naming `anyLarge(_:)` are removed.
        case rowsRemoved
        /// H's mutation scan row is removed.
        case scanRemoved

        /// The command's name.
        var testDescription: String {
            "\(self)"
        }

        /// The SQL that carries the command out on snapshot `id`; nil for
        /// `intact`.
        func statement(id: Int64) -> String? {
            switch self {
            case .collectorFailed:
                return "UPDATE collectorRun SET state = 'failed' WHERE snapshotId = \(id) "
                    + "AND name = '\(MutationAdapter.name)'"

            case .intact:
                return nil

            case .readFailed:
                return "UPDATE mutant SET place = 'nowhere' WHERE snapshotId = \(id) AND ordinal = 0"

            case .rowsRemoved:
                return "DELETE FROM mutant WHERE snapshotId = \(id) AND place = 'record' "
                    + "AND owner = '\(MutationCarryTarget.anyLarge.key)'"

            case .scanRemoved:
                return "DELETE FROM mutationScan WHERE snapshotId = \(id)"
            }
        }
    }
}
