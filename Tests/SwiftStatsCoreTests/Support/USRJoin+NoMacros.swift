//
//  USRJoin+NoMacros.swift
//  SwiftStatsCoreTests
//
//  The USR join of records whose files hold no freestanding macro.
//

@testable import SwiftStatsCore

extension USRJoin {
    /// The join of `snapshot`'s definitions to `records`, those of `files`
    /// that aren't among `changedFiles`.
    init(snapshot: IndexSnapshot, records: [FunctionRecord], files: Set<String>, changedFiles: Set<String>) {
        self.init(
            snapshot: snapshot,
            records: records,
            files: files,
            changedFiles: changedFiles,
            macroArguments: [:]
        )
    }
}
