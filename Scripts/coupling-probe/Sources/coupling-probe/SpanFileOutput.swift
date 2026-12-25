//
//  SpanFileOutput.swift
//  coupling-probe
//
//  One file's spans, in source order (an outer one before those inside
//  it), and whether the file read and decoded as UTF-8.
//

/// A file's spans.
struct SpanFileOutput: Encodable {
    /// The path as the request gave it.
    let path: String
    /// Whether the file read and decoded as UTF-8.
    let readable: Bool
    /// The spans, in source order.
    let spans: [Span]
}
