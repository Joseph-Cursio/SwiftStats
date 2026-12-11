//
//  SiteFileOutput.swift
//  coupling-probe
//
//  One file's answers, in the request's order, and whether the file read
//  and decoded as UTF-8 (when it didn't, no mention in it is found).
//

/// A file's classified mentions.
struct SiteFileOutput: Encodable {
    /// The path as the request gave it.
    let path: String
    /// Whether the file read and decoded as UTF-8.
    let readable: Bool
    /// Whether it starts with a byte order mark.
    let byteOrderMark: Bool
    /// One answer per mention, in the request's order.
    let sites: [SiteAnswer]
}
