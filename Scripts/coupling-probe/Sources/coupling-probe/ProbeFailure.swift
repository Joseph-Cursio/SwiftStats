//
//  ProbeFailure.swift
//  coupling-probe
//
//  The probe's one error: bad arguments, a describe that doesn't run or
//  decode, or a platform table that can't be found.
//

/// Why the probe stopped, in words for standard error.
struct ProbeFailure: Error {
    /// The exit status for every failure.
    static let exitStatus: Int32 = 2

    /// What went wrong.
    let message: String
}
