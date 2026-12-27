//
//  FunctionNaming.swift
//  SwiftStatsCoreTests
//
//  The ways a function's record can hold the USR that its local types' begin
//  with, or not hold it (M7b, design §3.5).
//

@testable import SwiftStatsCore

/// The USRs a function's record holds.
enum FunctionNaming: String, CaseIterable, Sendable {
    /// None: "those in a function with no USR".
    case absent
    /// The one its local types' begin with, as its accessor's: a subscript's
    /// getter.
    case accessor
    /// An Objective-C one, which they don't begin with.
    case objectiveC
    /// The one they begin with.
    case usr

    /// Whether both sides can name the function by it.
    var isNamed: Bool {
        self == .usr || self == .accessor
    }

    /// The entry of the function record `key`, whose local types' USRs begin
    /// with `start`.
    func entry(of key: String, start: String) -> IndexRecordUSR {
        switch self {
        case .absent:
            .naming(key, usr: nil, accessor: nil)

        case .accessor:
            .naming(key, usr: "s:\(key)p", accessor: start)

        case .objectiveC:
            .naming(key, usr: "c:\(key)", accessor: nil)

        case .usr:
            .naming(key, usr: start, accessor: nil)
        }
    }
}
