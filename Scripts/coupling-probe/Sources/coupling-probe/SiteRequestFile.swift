//
//  SiteRequestFile.swift
//  coupling-probe
//
//  One file of a sites request: the type mentions in it, and the positions
//  at which the index files an occurrence of a package type or of a
//  constructor of one (M7b design §5.3 step 2: what makes `A.B(…)` and
//  `A.B.self` a qualifier). The checker computes both from its own read of
//  the index; the probe only reads syntax.
//

/// A file and its mentions.
struct SiteRequestFile: Decodable {
    /// The path relative to the request's root.
    let path: String
    /// The type mentions to classify.
    let mentions: [SiteMention]
    /// Where the file holds a package-type or package-constructor occurrence.
    let qualifiers: [SitePosition]
}
