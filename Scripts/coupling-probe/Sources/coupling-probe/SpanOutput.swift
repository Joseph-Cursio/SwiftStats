//
//  SpanOutput.swift
//  coupling-probe
//
//  The spans mode's JSON: every requested file's spans, in the request's
//  order.
//

/// What the spans mode writes.
struct SpanOutput: Encodable {
    /// The files, in the request's order.
    let files: [SpanFileOutput]
}
