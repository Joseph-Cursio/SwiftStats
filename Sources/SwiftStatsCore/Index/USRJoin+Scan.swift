//
//  USRJoin+Scan.swift
//  SwiftStatsCore
//
//  The USR join of what the index collector and the coverage links read of
//  a scan.
//

extension USRJoin {
    /// The join of `snapshot`'s definitions to the records of `scan`, those
    /// of its files that aren't among `changedFiles`.
    init(snapshot: IndexSnapshot, scan: IndexAdapter.Scan, changedFiles: Set<String>) {
        self.init(
            snapshot: snapshot,
            records: scan.records,
            files: Set(scan.files.map(\.path)),
            changedFiles: changedFiles,
            macroArguments: scan.macroArguments
        )
    }
}
