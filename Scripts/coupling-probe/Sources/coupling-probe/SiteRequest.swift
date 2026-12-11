//
//  SiteRequest.swift
//  coupling-probe
//
//  The input of `coupling-probe sites <positions.json>`: a package root and
//  the files whose type mentions the checker wants classified.
//

/// What the sites mode reads.
struct SiteRequest: Decodable {
    /// The package root the paths are relative to.
    let root: String
    /// The files, each with its mentions.
    let files: [SiteRequestFile]
}
