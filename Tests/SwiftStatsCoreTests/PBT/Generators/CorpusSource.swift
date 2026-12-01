//
//  CorpusSource.swift
//  SwiftStatsCoreTests
//
//  One Swift file of a source corpus, read once with what a trivia edit
//  needs: its bytes as stored, a byte order mark included; where each
//  token starts, after its leading trivia; where each line starts and
//  where its line break begins; the tokens strictly inside the syntax its
//  keys are rendered from (`KeyParts`), which aimed edits land in;
//  whether its top level holds a statement, which P4.5's top-level
//  draws read; and the shape of its parse, which an edited copy must
//  keep (`SyntaxShape`). Every offset counts the stored
//  bytes, so line 1 starts after a byte order mark and no edit lands
//  before one. The file is decoded and parsed as a scan decodes it
//  (`ParsedFileHarness`).
//

import Foundation
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// One Swift file of a source corpus.
struct CorpusSource: Sendable, CustomTestStringConvertible {
    /// The line feed byte.
    static let lineFeed = UInt8(ascii: "\n")
    /// The carriage return byte.
    static let carriageReturn = UInt8(ascii: "\r")

    /// The file's path, relative to the corpus folder.
    let path: String
    /// The file's bytes, as stored.
    let bytes: [UInt8]
    /// The length of the byte order mark the bytes start with: 3, or 0
    /// for none.
    let markLength: Int
    /// The offset of each token's first byte, after its leading trivia,
    /// in order, the end-of-file token last.
    let tokenStarts: [Int]
    /// The offset of each line's first byte, in order: line 1 starts after
    /// the byte order mark.
    let lineStarts: [Int]
    /// The offset at which each line's break begins (its LF, or the CR of
    /// a CR LF), in order; the last line's is the file's length.
    let lineEnds: [Int]
    /// The indices in `tokenStarts` of the tokens strictly inside a key
    /// part (`KeyParts`), ascending.
    let keyTokens: [Int]
    /// The indices in `tokenStarts` of the tokens strictly inside an `#if`
    /// condition or an extension header, ascending.
    let headerTokens: [Int]
    /// Whether the file's top level holds an item other than a declaration,
    /// looking into the clauses of a file-scope `#if`: only such a file can
    /// hold a literal in top-level code (`LiteralEditGen.topLevelSites(in:)`).
    let hasFileScopeStatement: Bool
    /// The shape of the file's parse.
    let shape: SyntaxShape

    /// The path, which names the file in a report.
    var testDescription: String {
        path
    }

    /// The bytes as `Data`, as a scan reads them.
    var data: Data {
        Data(bytes)
    }

    /// The file at `path` whose bytes are `bytes`, or nil when they aren't
    /// UTF-8 (a scan skips such a file).
    init?(path: String, bytes: [UInt8]) {
        guard let file = ParsedFileHarness.decoded(Data(bytes), path: path) else {
            return nil
        }
        let mark = file.hasByteOrderMark ? ParsedFileHarness.byteOrderMarkBytes.count : 0
        self.path = path
        self.bytes = bytes
        markLength = mark
        tokenStarts = file.tree.tokens(viewMode: .sourceAccurate).map { token in
            token.positionAfterSkippingLeadingTrivia.utf8Offset + mark
        }
        let feeds = bytes.indices.filter { bytes[$0] == Self.lineFeed }
        lineStarts = [mark] + feeds.map { $0 + 1 }
        lineEnds = feeds.map { feed in
            feed > mark && bytes[feed - 1] == Self.carriageReturn ? feed - 1 : feed
        } + [bytes.count]
        let parts = KeyParts(of: file.tree)
        keyTokens = parts.keyTokens
        headerTokens = parts.headerTokens
        hasFileScopeStatement = Self.holdsStatement(file.tree.statements)
        shape = SyntaxShape(of: file.tree)
    }

    /// The source text `text` as a file at `path`, after a byte order mark
    /// when `byteOrderMark` is set.
    init?(path: String, text: String, byteOrderMark: Bool) {
        self.init(path: path, bytes: Array(ParsedFileHarness.bytes(of: text, byteOrderMark: byteOrderMark)))
    }

    /// Whether `items` hold an item other than a declaration, looking into
    /// the clauses of each `#if` among them.
    static func holdsStatement(_ items: CodeBlockItemListSyntax) -> Bool {
        items.contains { item in
            guard case .decl(let declaration) = item.item else {
                return true
            }
            return declaration.as(IfConfigDeclSyntax.self)?.clauses.contains { clause in
                guard case .statements(let nested)? = clause.elements else {
                    return false
                }
                return holdsStatement(nested)
            } ?? false
        }
    }

    /// The index of the line holding the byte at `offset`, from 0.
    func lineIndex(at offset: Int) -> Int {
        max(0, (lineStarts.firstIndex { $0 > offset } ?? lineStarts.count) - 1)
    }

    /// Where the byte at `offset` is, as a record's range counts: lines
    /// from 1, UTF-8 columns from 1, line 1's counting a byte order mark.
    func position(of offset: Int) -> SourcePosition {
        let index = lineIndex(at: offset)
        let lineStart = index == 0 ? 0 : lineStarts[index]
        return SourcePosition(line: index + 1, column: offset - lineStart + 1)
    }
}
