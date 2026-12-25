//
//  SpanRequest.swift
//  coupling-probe
//
//  The input of `coupling-probe spans <files.json>`: a package root and the
//  files whose spans the coverage checker wants.
//

/// What the spans mode reads.
struct SpanRequest: Decodable {
    /// The package root the paths are relative to.
    let root: String
    /// The files' paths.
    let files: [String]
}
