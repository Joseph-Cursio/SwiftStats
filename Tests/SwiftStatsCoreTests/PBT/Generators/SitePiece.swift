//
//  SitePiece.swift
//  SwiftStatsCoreTests
//
//  A `SiteSnippet` with a gap at each of its joints.
//

/// A snippet as a drawn world writes it.
struct SitePiece: Sendable {
    /// The snippet.
    let snippet: SiteSnippet
    /// The style of the gap at each of its joints, in order.
    let gaps: [SiteGap]

    /// The gaps' texts.
    var fillers: [String] {
        zip(snippet.joints, gaps).map { joint, gap in gap.text(at: joint) }
    }

    /// The piece's text.
    var text: String {
        snippet.text(filling: fillers)
    }

    /// `snippet` with, at each joint, the style that joint's pick of
    /// `picks` chooses among those the joint takes.
    init(_ snippet: SiteSnippet, picks: [Int]) {
        self.snippet = snippet
        gaps = zip(snippet.joints, picks).map { joint, pick in
            let styles = SiteGap.styles(at: joint)
            return styles[pick % styles.count]
        }
    }

    /// `snippet` with the least at every joint.
    init(_ snippet: SiteSnippet) {
        self.init(snippet, picks: snippet.joints.map { _ in 0 })
    }
}
