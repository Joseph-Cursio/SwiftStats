//
//  SwiftTestingEvent.swift
//  SwiftStatsCore
//
//  One line of the event stream Swift Testing writes for
//  `swift test --event-stream-output-path` (M5), as far as `FailedTests`
//  reads it. Every version of the stream has these fields.
//

/// A line of Swift Testing's event stream.
struct SwiftTestingEvent: Decodable {
    /// What happened.
    struct Payload: Decodable {
        /// The kind of event, such as `issueRecorded`.
        let kind: String
        /// What Swift Testing prints about it.
        let messages: [Message]
        /// The test or suite it happened in, when there is one.
        let testID: String?
    }

    /// A line Swift Testing prints.
    struct Message: Decodable {
        /// The kind of mark in front of it: `fail` for a failure,
        /// `passWithKnownIssue` for a known issue, `warning` for a warning.
        let symbol: String
    }

    /// `event`, or `test` for a line that only describes a test.
    let kind: String
    /// What happened.
    let payload: Payload
}
