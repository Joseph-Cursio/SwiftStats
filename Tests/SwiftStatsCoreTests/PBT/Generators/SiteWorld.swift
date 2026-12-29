//
//  SiteWorld.swift
//  SwiftStatsCoreTests
//
//  A file made of a few `SiteSnippet`s, with what the index files in it:
//  the input `ReferenceSitePBT` classes. The pieces share one small pool of
//  names, so each is a decoy for the others: a class looked up by a name,
//  or at another piece's place, would be another piece's. A piece written
//  for a file that isn't parsed goes into a second file, which the parsed
//  ones leave out. Positions are read with `ByteAnchor`, never with the
//  product's `TreeOffsets`.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Pieces of Swift in a file, with their occurrences.
struct SiteWorld: Sendable, CustomTestStringConvertible {
    /// An occurrence and what its site must be.
    struct Mention: Sendable {
        /// The file it is in.
        let file: String
        /// The occurrence.
        let occurrence: IndexOccurrenceFact
        /// What the snippet's words give for it.
        let expected: SiteExpectation
        /// The kind of place its snippet is written for.
        let context: SiteContext
    }

    /// The parsed file's path.
    static let path = "Sources/M/Drawn.swift"
    /// The path of the file that isn't parsed.
    static let unparsedPath = "Sources/M/Unparsed.swift"
    /// What a file starts with when no piece's mention does.
    static let opening = "import Core"
    /// The label of a world with a piece at its first byte.
    static let leads = "a mention at byte 0"
    /// What a package type's USR, and its constructor's, starts with.
    private static let packageLead = "s:pkg."

    /// The piece at the parsed file's first byte, if any: one whose mention
    /// stands there.
    let lead: SitePiece?
    /// The other pieces, in order.
    let pieces: [SitePiece]
    /// Whether the files start with a byte order mark.
    let hasByteOrderMark: Bool
    /// The line break between two pieces.
    let lineBreak: String

    /// The parsed file's text, readable.
    var testDescription: String {
        let texts = [Self.path, Self.unparsedPath].filter { pieces(in: $0).isEmpty == false }
            .map { "\($0): \(text(of: $0).debugDescription)" }
        return PBTTrace.ascii((hasByteOrderMark ? "marked, " : "") + texts.joined(separator: "; "))
    }

    /// The classes it falls in: its pieces' contexts, and a piece at the
    /// first byte.
    var labels: [String] {
        let contexts = Set((pieces + (lead.map { [$0] } ?? [])).map(\.snippet.context))
        return SiteContext.allCases.filter(contexts.contains).map(Self.label) + (lead == nil ? [] : [Self.leads])
    }

    /// Every occurrence, with what its site must be.
    var filed: [Mention] {
        [Self.path, Self.unparsedPath].flatMap(filed(in:))
    }

    /// The occurrences that are type mentions, which are asked for.
    var asked: [Mention] {
        filed.filter { $0.expected != .notAsked }
    }

    /// Every occurrence by its file, as the index files them.
    var occurrences: [String: [IndexOccurrenceFact]] {
        Dictionary(grouping: filed, by: \.file).mapValues { $0.map(\.occurrence) }
    }

    /// The parsed file as a scan parses it, by path.
    var parsed: [String: ParsedFile] {
        SourceDecoding.parsedFile(Data(bytes(of: Self.path)), path: Self.path).map { [Self.path: $0] } ?? [:]
    }

    /// The label of a world with a piece of `context`.
    static func label(_ context: SiteContext) -> String {
        "context \(context)"
    }

    /// Whether `occurrence` is of a package type or a constructor of one.
    static func namesPackageType(_ occurrence: IndexOccurrenceFact) -> Bool {
        occurrence.usr.text.hasPrefix(packageLead)
    }

    /// The symbol `mark` names: its USR and its raw kind.
    private static func symbol(of mark: SiteMark) -> (usr: String, kind: Int) {
        switch mark.filing {
        case .constructor:
            (packageLead + mark.place + ".init", IndexSymbolKind.constructor)

        case .enumCase:
            ("s:case." + mark.name, IndexSymbolKind.enumConstant)

        case .staticMember:
            ("s:member." + mark.name, IndexSymbolKind.staticMethod)

        case .type:
            (packageLead + mark.name, IndexSymbolKind.struct)

        case .typeAlias:
            ("s:alias." + mark.name, IndexSymbolKind.typealias)
        }
    }

    /// The occurrence of `mark` at `position`.
    private static func occurrence(of mark: SiteMark, at position: SourcePosition) -> IndexOccurrenceFact {
        let symbol = symbol(of: mark)
        return IndexOccurrenceFact(
            line: position.line,
            column: position.column,
            roles: IndexSymbolKind.Role.reference,
            usr: SpelledName(symbol.usr),
            name: mark.name,
            kind: symbol.kind,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0,
            relations: []
        )
    }

    /// The pieces in the file at `path`, in order.
    func pieces(in path: String) -> [SitePiece] {
        ((lead.map { [$0] } ?? []) + pieces).filter { $0.snippet.isParsed == (path == Self.path) }
    }

    /// The text of the file at `path`, without a byte order mark.
    func text(of path: String) -> String {
        let opened = lead != nil && path == Self.path ? [] : [Self.opening]
        return (opened + pieces(in: path).map(\.text)).joined(separator: lineBreak)
    }

    /// The bytes of the file at `path`, its byte order mark included.
    private func bytes(of path: String) -> [UInt8] {
        (hasByteOrderMark ? ByteAnchor.byteOrderMark : []) + Array(text(of: path).utf8)
    }

    /// The occurrences in the file at `path`, piece by piece.
    private func filed(in path: String) -> [Mention] {
        let anchor = ByteAnchor(bytes(of: path))
        var start = lead != nil && path == Self.path ? 0 : (Self.opening + lineBreak).utf8.count
        var found: [Mention] = []
        for piece in pieces(in: path) {
            for mark in piece.snippet.marks {
                guard let offset = piece.snippet.offset(of: mark.place, filling: piece.fillers) else {
                    Issue.record("\(piece.snippet.template) has no \(mark.place)")
                    continue
                }
                found.append(Mention(
                    file: path,
                    occurrence: Self.occurrence(of: mark, at: anchor.position(of: start + offset)),
                    expected: mark.expected,
                    context: piece.snippet.context
                ))
            }
            start += (piece.text + lineBreak).utf8.count
        }
        return found
    }
}
