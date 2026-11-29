//
//  CommaEditGen.swift
//  SwiftStatsCoreTests
//
//  One trailing comma of a real file added or removed, for P4.4 (design
//  §4.2): a corpus file, drawn by its index, and one place before a `)`,
//  `]` or `>`. Where the token before the closer is a comma, the comma is
//  removed; where it is anything but an opener (`(`, `[`, `<`) the comma
//  goes right after it. Whether that is still the same code is the
//  reparse's call: the edited bytes must parse to the original's node
//  kinds, tokens aside, and to its tokens with that one comma added or
//  removed. So a comma that changes the node kinds, such as one ending an
//  array type in a signature (`[Int,]`), is refused, and the file is
//  drawn again, as a file with no place is. A comma that keeps them is
//  kept, even where it ends no list of several: a parenthesised
//  expression (`if (x,)`, `return (x,)`) and an array type in an
//  expression (`[Int,]()`) parse to the same kinds with one comma more,
//  and the compiler accepts them (SE-0439).
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import SwiftSyntax

/// Generators of one trailing comma of a corpus file, added or removed.
enum CommaEditGen {
    /// The largest place index drawn, taken modulo a file's count of
    /// places (assumed: past any fixture file's count, so the index falls
    /// about evenly over them).
    static let largestPick = 65_535
    /// The comma byte.
    static let comma = UInt8(ascii: ",")

    /// What the meta-test and P4.4's tally count for each change.
    static let changeLabels: [CommaSite.Change: String] = [
        .addition: "a trailing comma added", .removal: "a trailing comma removed"
    ]
    /// What they count for each closer.
    static let closerLabels = [")": "before )", "]": "before ]", ">": "before >"]
    /// What they count when a body or a file-scope statement holds the place.
    static let inBody = "a comma in a body"
    /// What they count when a declaration's signature, an attribute or a
    /// type holds the place, which a key may render.
    static let inDeclaration = "a comma in a declaration"

    /// A file of `corpus`, which must hold some file with a place the
    /// reparse keeps, and one such place of it, edited.
    static func cases(in corpus: [CorpusSource]) -> Generator<CommaCase, AnySequence<Any>> {
        zip(Gen<Int>.value(in: corpus.indices), Gen<Int>.value(in: 0...largestPick))
            .compactMap { index, pick in
                CommaCase(source: corpus[index], fileIndex: index, pick: pick)
            }
            .eraseToAny()
    }

    /// The places of `source` where a trailing comma can be added or
    /// removed, in order.
    static func sites(in source: CorpusSource) -> [CommaSite] {
        guard let file = ParsedFileHarness.decoded(source.data, path: source.path) else {
            return []
        }
        let tokens = Array(file.tree.tokens(viewMode: .all))
        return tokens.indices.dropFirst().compactMap { index in
            let closer = tokens[index]
            let previous = tokens[index - 1]
            guard isCloser(closer.tokenKind), closer.presence == .present, previous.presence == .present,
                  isOpener(previous.tokenKind) == false else {
                return nil
            }
            let isRemoval = previous.tokenKind == .comma
            let textOffset = isRemoval
                ? previous.positionAfterSkippingLeadingTrivia.utf8Offset
                : previous.endPositionBeforeTrailingTrivia.utf8Offset
            let isTopLevel = LiteralEditGen.isInFileScopeStatement(textOffset, items: file.tree.statements)
            return CommaSite(
                change: isRemoval ? .removal : .addition,
                offset: textOffset + source.markLength,
                closer: closer.text,
                token: index - 1,
                position: source.position(of: textOffset + source.markLength),
                isInBody: LiteralEditGen.isAllowed(previous, isTopLevel: isTopLevel)
            )
        }
    }

    /// Whether `kind` closes a list: `)`, `]` or `>`.
    static func isCloser(_ kind: TokenKind) -> Bool {
        kind == .rightParen || kind == .rightSquare || kind == .rightAngle
    }

    /// Whether `kind` opens one: `(`, `[` or `<`.
    static func isOpener(_ kind: TokenKind) -> Bool {
        kind == .leftParen || kind == .leftSquare || kind == .leftAngle
    }

    /// `source`'s bytes with the comma at `site` added or removed.
    static func edited(_ source: CorpusSource, at site: CommaSite) -> [UInt8] {
        let head = Array(source.bytes[..<site.offset])
        switch site.change {
        case .addition:
            return head + [comma] + Array(source.bytes[site.offset...])

        case .removal:
            return head + Array(source.bytes[(site.offset + 1)...])
        }
    }

    /// Whether `bytes`, `source`'s with the comma at `site` added or
    /// removed, parse to `source`'s node kinds, tokens aside, and to its
    /// tokens with that one comma added after token `site.token` or
    /// removed there.
    static func changesOnlyTheComma(_ bytes: [UInt8], at site: CommaSite, in source: CorpusSource) -> Bool {
        guard let file = ParsedFileHarness.decoded(Data(bytes), path: source.path) else {
            return false
        }
        let shape = SyntaxShape(of: file.tree)
        guard shape.nodes.filter({ $0 != .token }) == source.shape.nodes.filter({ $0 != .token }) else {
            return false
        }
        var expected = source.shape.tokens
        switch site.change {
        case .addition:
            expected.insert(SyntaxShape.Token(kind: .comma, text: ",", presence: .present), at: site.token + 1)

        case .removal:
            expected.remove(at: site.token)
        }
        return shape.tokens == expected
    }

    /// The classes `comma` falls in, for P4.4's tally and the meta-test:
    /// its change, its closer, and whether a body holds it.
    static func labels(of comma: CommaCase) -> [String] {
        [
            changeLabels[comma.site.change, default: "\(comma.site.change)"],
            closerLabels[comma.site.closer, default: comma.site.closer],
            comma.site.isInBody ? inBody : inDeclaration
        ]
        .sorted()
    }
}
