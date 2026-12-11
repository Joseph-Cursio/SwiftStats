//
//  StoreError.swift
//  SwiftStatsCore
//
//  Why the snapshot store couldn't do what was asked (PRD §9), or wouldn't:
//  a scan may not replace coverage (M5), mutation results (M6) or T1
//  results (M7) it can't carry, or can't read, `scan --mutation --since`
//  needs a stored snapshot whose mutation results it can merge with (M6),
//  and coupling rows that don't read are damaged (M7b).
//

/// A snapshot store failure.
public enum StoreError: Error, CustomStringConvertible, Equatable {
    /// A stored report, or rows beside it, can't be read: the report is
    /// in an encoding the store doesn't know, isn't raw DEFLATE, doesn't
    /// decompress to its recorded length or isn't the JSON expected, or
    /// rows are missing, inconsistent or don't decode. A save throws it
    /// too when the snapshot row it inserts gets no id.
    case corruptReport(String)
    /// The snapshot a scan would replace holds coverage, collected at
    /// `collectedAt`, that the scan didn't collect and can't carry, for
    /// `reason` (M5); `snapshot` names the snapshot.
    case coverageNotKept(snapshot: String, collectedAt: String, reason: String)
    /// Snapshot `snapshot`'s coupling rows (store v7: the 25 function
    /// columns and the syntax tables) can't be read, for `reason`: an enum
    /// column holds no known raw value, a JSON column doesn't read, a
    /// group of columns is partly null, or the rows don't fit together
    /// (M7b, design §7.2).
    case damagedCoupling(snapshot: Int64, reason: String)
    /// The snapshot a scan would replace holds coverage too damaged to
    /// read, for `reason`, that the scan didn't collect (M5); `snapshot`
    /// names the snapshot.
    case damagedCoverage(snapshot: String, reason: String)
    /// The snapshot a scan would replace holds T1 results too damaged to
    /// read, for `reason`, that the scan didn't collect (M7, design §9.4);
    /// `snapshot` names the snapshot.
    case damagedIndex(snapshot: String, reason: String)
    /// The snapshot a scan would replace holds mutation results too
    /// damaged to read, for `reason`, that the scan didn't collect (M6,
    /// design §6.4); `snapshot` names the snapshot.
    case damagedMutation(snapshot: String, reason: String)
    /// The snapshot a scan would replace holds T1 results (the index
    /// build's, the index's and outskirts'), collected at `collectedAt`,
    /// that the scan didn't collect and can't carry, for `reason` (M7,
    /// design §9.4); `snapshot` names the snapshot.
    case indexNotKept(snapshot: String, collectedAt: String, reason: String)
    /// The snapshot a scan would replace holds mutation results, collected
    /// at `collectedAt`, that the scan didn't collect and can't carry, for
    /// `reason` (M6, design §6.4); `snapshot` names the snapshot.
    case mutationNotKept(snapshot: String, collectedAt: String, reason: String)
    /// A scan whose SwiftMutator run ran couldn't store its snapshot, for
    /// `refusal`, the save's own error; the run's results are kept, so
    /// `scan --mutation --resume` stores them without running SwiftMutator
    /// again (M6, design §6.4, as built). `advised` says the refusal names
    /// scans that let the snapshot be stored, which the resume joins.
    case mutationResultsKept(refusal: String, advised: Bool)
    /// The store holds migrations this build doesn't know.
    case newerStore(String)
    /// `scan --mutation --since` found no stored mutation results it can
    /// merge with, for the reason given (M6, design §6.1).
    case noMutationBase(String)
    /// No snapshot matched.
    case noSnapshot(String)
    /// A stored report was written with another report schema.
    case reportSchema(stored: Int, current: Int)
    /// The working tree has changes no stored snapshot covers.
    case workingTreeChanged(String)

    /// The message the command line shows.
    public var description: String {
        switch self {
        case .newerStore(let path):
            "the store at \(path) was written by a newer SwiftStats; use that version or another --store"

        case let .reportSchema(stored, current):
            "this snapshot's report was written with schema \(stored) and this SwiftStats reads \(current); "
                + "rescan the commit to rebuild it"

        case .corruptReport(let reason):
            "a stored report is damaged: \(reason)"

        case let .coverageNotKept(snapshot, collectedAt, reason):
            "the snapshot of \(snapshot) holds coverage from \(collectedAt) that this scan can't keep (\(reason)); "
                + "run scan --coverage to collect it again, or --drop-coverage to replace it"

        case let .damagedCoverage(snapshot, reason):
            "the snapshot of \(snapshot) holds coverage too damaged to read (\(reason)); "
                + "run scan --coverage to collect it again, or --drop-coverage to replace it without its coverage"

        case let .indexNotKept(snapshot, collectedAt, reason):
            "the snapshot of \(snapshot) holds index results from \(collectedAt) that this scan can't keep "
                + "(\(reason)); run scan --index to collect them again, or --drop-index to replace them"

        case let .damagedCoupling(snapshot, reason):
            "the coupling rows of snapshot \(snapshot) are damaged (\(reason)); rescan its commit to rebuild them"

        case let .damagedIndex(snapshot, reason):
            "the snapshot of \(snapshot) holds index results too damaged to read (\(reason)); "
                + "run scan --index to collect them again, or --drop-index to replace it without them"

        case let .mutationNotKept(snapshot, collectedAt, reason):
            "the snapshot of \(snapshot) holds mutation results from \(collectedAt) that this scan can't keep "
                + "(\(reason)); run scan --mutation to collect them again, or --drop-mutation to replace them"

        case let .damagedMutation(snapshot, reason):
            "the snapshot of \(snapshot) holds mutation results too damaged to read (\(reason)); "
                + "run scan --mutation to collect them again, or --drop-mutation to replace it without them"

        case let .mutationResultsKept(refusal, advised):
            "\(refusal); this scan's SwiftMutator results are kept: "
                + (advised
                    ? "add --mutation --resume to either scan to store them"
                    : "scan --mutation --resume stores them")
                + " without running SwiftMutator again"

        case .noMutationBase(let reason):
            "scan --mutation --since: \(reason)"

        case .noSnapshot(let what):
            "no snapshot of \(what); run `swiftstats scan` first"

        case .workingTreeChanged(let package):
            "\(package)'s working tree has changed since its last scan; run `swiftstats scan`, "
                + "or pass --commit HEAD for HEAD's clean snapshot"
        }
    }
}
