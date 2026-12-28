//
//  IndexRecordUSR+Naming.swift
//  SwiftStatsCoreTests
//
//  What the `index` block says of a function record's USRs, from which the
//  cross-check finds the function a local type is in (M7b, design §3.5).
//

@testable import SwiftStatsCore

extension IndexRecordUSR {
    /// The entry of the function record `key`: its USR, or a reason it has
    /// none, and its accessor's.
    static func naming(_ key: String, usr: String?, accessor: String?) -> Self {
        Self(
            key: key,
            usr: usr,
            usrAccessor: accessor,
            reason: usr == nil ? .unexplained : nil,
            coupling: nil
        )
    }
}
