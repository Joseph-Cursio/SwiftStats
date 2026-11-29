//
//  TriviaEdit.swift
//  SwiftStatsCoreTests
//
//  One edit of a file's trivia as decisions (design §3, §4.2): what it
//  inserts or changes, and where, as an index into the file's tokens
//  taken modulo their count, so any edit applies to any file and shrinks
//  toward the first token. An edit inserts spaces or tabs before a token,
//  a line break before a token, a block comment before a token, a line
//  comment at the end of a token's line, blank lines above a token's line,
//  or spaces at the start of each of `span` lines from a token's line (a
//  re-indent); or it ends `span` lines from a token's line, or every line,
//  in CR LF instead of LF; or it adds a byte order mark to a file without
//  one and removes it from a file with one. An edit that inserts before a
//  token may be aimed: its index then counts only the tokens strictly
//  inside a key part, or inside an `#if` condition or extension header
//  (`CorpusSource.keyTokens`, `headerTokens`), each falling back to the
//  next wider set when the file has none. `TriviaEditor` applies a list
//  of them; whether the result is trivia only is for the reparse to say
//  (`TriviaEditGen.keptIndices(of:in:)`).
//

import Testing

/// One edit of a file's trivia as decisions.
struct TriviaEdit: Hashable, Sendable, CustomTestStringConvertible {
    /// What an edit does.
    enum Kind: Hashable, Sendable, CaseIterable {
        /// Inserts `amount` line feeds at the start of the token's line.
        case blankLines
        /// Inserts a block comment before the token.
        case blockComment
        /// Adds a byte order mark to a file without one, and removes it
        /// from a file with one.
        case byteOrderMark
        /// Ends every line that ends in LF alone in CR LF instead.
        case crlfFile
        /// Ends in CR LF instead each of `span` lines from the token's
        /// line that ends in LF alone.
        case crlfLines
        /// Inserts `amount` spaces at the start of each of `span` lines
        /// from the token's line.
        case indent
        /// Inserts a line feed before the token.
        case lineBreak
        /// Inserts a line comment at the end of the token's line, before
        /// its line break.
        case lineComment
        /// Inserts `amount` spaces before the token.
        case spaces
        /// Inserts `amount` tabs before the token.
        case tabs
    }

    /// Which of a file's tokens an edit that inserts before a token is
    /// placed among.
    enum Aim: Hashable, Sendable, CaseIterable {
        /// All of them.
        case anywhere
        /// Those strictly inside a key part, else all.
        case keyPart
        /// Those strictly inside an `#if` condition or an extension
        /// header, else those inside a key part, else all.
        case header
    }

    /// The kinds that insert before a token, which an aim places.
    static let inLineKinds: Set<Kind> = [.spaces, .tabs, .blockComment, .lineBreak]

    /// The line comments an edit inserts, each after a space: plain, a
    /// doc comment of accented letters and an emoji, and a mark.
    static let lineComments = [" // note", " /// \u{E9}t\u{E9} \u{1F642}", " // MARK: - Part"]
    /// The block comments an edit inserts: plain, a doc comment of
    /// accented letters and an emoji, and one holding an operator. None
    /// holds `/*` or `*/` inside, since block comments nest.
    static let blockComments = ["/* note */", "/** \u{E9}t\u{E9} \u{1F642} */", "/* x == 1 */"]

    /// What the edit does.
    let kind: Kind
    /// The token it is placed by, as an index taken modulo the file's
    /// token count.
    let token: Int
    /// How many spaces, tabs or blank lines it inserts.
    let amount: Int
    /// How many lines a re-indent or a CR LF edit covers.
    let span: Int
    /// Which comment it inserts, as an index taken modulo the list's count.
    let variant: Int
    /// Which tokens it is placed among, when it inserts before a token.
    let aim: Aim

    /// Whether the edit inserts before a token, so its aim places it.
    var isInLine: Bool {
        Self.inLineKinds.contains(kind)
    }

    /// The line comment a line comment edit inserts.
    var lineComment: String {
        Self.lineComments[variant % Self.lineComments.count]
    }

    /// The block comment a block comment edit inserts.
    var blockComment: String {
        Self.blockComments[variant % Self.blockComments.count]
    }

    /// What the edit does, and where, as drawn: its token index isn't yet
    /// taken modulo a file's count (`TriviaEditor.description(of:in:)`
    /// says where it lands in a file), and an in-line edit names its aim.
    var testDescription: String {
        guard isInLine, aim != .anywhere else {
            return drawnText
        }
        return drawnText + (aim == .keyPart ? ", aimed inside a key part" : ", aimed inside a header")
    }

    /// What the edit does, and where, as drawn, its aim aside.
    private var drawnText: String {
        switch kind {
        case .blankLines:
            return "\(amount) blank lines above token \(token)'s line"

        case .blockComment:
            return "\(blockComment.debugDescription) before token \(token)"

        case .byteOrderMark:
            return "byte order mark toggled"

        case .crlfFile:
            return "every line in CR LF"

        case .crlfLines:
            return "\(span) lines from token \(token)'s in CR LF"

        case .indent:
            return "\(amount) spaces indenting \(span) lines from token \(token)'s"

        case .lineBreak:
            return "line break before token \(token)"

        case .lineComment:
            return "\(lineComment.debugDescription) ending token \(token)'s line"

        case .spaces:
            return "\(amount) spaces before token \(token)"

        case .tabs:
            return "\(amount) tabs before token \(token)"
        }
    }
}
