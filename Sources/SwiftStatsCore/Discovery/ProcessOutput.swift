//
//  ProcessOutput.swift
//  SwiftStatsCore
//
//  What a finished command left behind, and how it ended.
//

import Foundation

/// A finished command's exit status and output.
struct ProcessOutput {
    /// The exit status, or the number of the signal that ended it.
    let status: Int32
    /// Whether it exited or a signal ended it.
    let termination: ProcessTermination
    /// Standard output.
    let output: Data
    /// Standard error, decoded as UTF-8 (empty when it isn't).
    let errorText: String

    /// What `process`, which has exited, left: `output` and `errorText`.
    init(process: Process, output: Data, errorText: String) {
        self.init(
            status: process.terminationStatus,
            termination: ProcessTermination(process),
            output: output,
            errorText: errorText
        )
    }

    /// What a command that ended with `status`, as `termination` says, left.
    private init(status: Int32, termination: ProcessTermination, output: Data, errorText: String) {
        self.status = status
        self.termination = termination
        self.output = output
        self.errorText = errorText
    }

    /// The same, with `output` as its standard output.
    func with(output: Data) -> Self {
        Self(status: status, termination: termination, output: output, errorText: errorText)
    }
}
