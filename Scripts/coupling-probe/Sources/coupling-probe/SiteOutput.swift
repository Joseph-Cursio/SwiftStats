//
//  SiteOutput.swift
//  coupling-probe
//
//  The sites mode's JSON: every requested file's answers, in the request's
//  order.
//

/// What the sites mode writes.
struct SiteOutput: Encodable {
    /// The files, in the request's order.
    let files: [SiteFileOutput]
}
