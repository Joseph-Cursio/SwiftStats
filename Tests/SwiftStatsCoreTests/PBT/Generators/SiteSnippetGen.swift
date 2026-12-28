//
//  SiteSnippetGen.swift
//  SwiftStatsCoreTests
//
//  Draws `SiteWorld`s: three pieces, each of a context drawn first and then
//  one of that context's rows, so that a context with one row comes as often
//  as one with ten; a gap at each joint; and at times a leading piece whose
//  mention stands at the file's first byte, which only a call through a type
//  can do. The table of rows is in the files beside this one, whose author
//  hadn't read the product; but `selectedPatterns` (`+PatternContexts`) came
//  later, from one who had.
//

import PropertyBased

/// Snippets with marked mentions, and the worlds made of them.
enum SiteSnippetGen {
    /// The pieces a world has beside a leading one: enough for decoys, few
    /// enough to read.
    static let pieceCount = 3
    /// The share of worlds with a leading piece.
    static let leadRate: Float = 0.12
    /// The share of worlds with a byte order mark.
    static let markRate: Float = 0.5
    /// The gap picks a piece draws. Forced: no row has more joints
    /// (`SiteSnippetGenTests` checks it).
    static let gapPicks = 32
    /// The picks a gap is drawn from: a multiple of the nine styles and of
    /// the five without a line break, so each style of a joint is as likely.
    static let gapRange = 0..<(SiteGap.allCases.count * SiteGap.onOneLine.count)
    /// The largest row pick, taken modulo the context's rows.
    static let largestPick = 1 << 20
    /// The line breaks between pieces.
    static let lineBreaks = ["\n", "\r\n", "\r"]

    /// The rows that can stand at a file's first byte.
    static let leads = contexts.filter(\.startsWithMention)
    /// Each context's rows, the contexts and rows in the table's order.
    static let rows: [[SiteSnippet]] = contexts.reduce(into: []) { groups, row in
        if let place = groups.firstIndex(where: { $0.first?.context == row.context }) {
            groups[place].append(row)
        } else {
            groups.append([row])
        }
    }

    /// The picks of a piece's gaps.
    private static let picks = Gen<Int>.value(in: gapRange).array(of: gapPicks)
    /// A piece of any context.
    private static let piece = zip(Pick.element(of: rows), Gen<Int>.value(in: 0...largestPick), picks)
        .map { rows, pick, picks in SitePiece(rows[pick % rows.count], picks: picks) }
    /// A leading piece, or none.
    private static let lead = zip(Gen.bool(leadRate), Pick.element(of: leads), picks)
        .map { hasLead, row, picks in hasLead ? SitePiece(row, picks: picks) : nil }

    /// The generator.
    static let drawn = zip(lead, piece.array(of: pieceCount), Gen.bool(markRate), Pick.element(of: lineBreaks))
        .map { lead, pieces, isMarked, lineBreak in
            SiteWorld(lead: lead, pieces: pieces, hasByteOrderMark: isMarked, lineBreak: lineBreak)
        }
}
