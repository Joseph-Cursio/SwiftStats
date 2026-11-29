//
//  AppendGen.swift
//  SwiftStatsCoreTests
//
//  A uniquely named function appended to a real file, for P4.11 (design
//  §4.2): a corpus file and one place: three times in four the end of a
//  type's members, in a file drawn among those whose tokens hold a
//  type's keyword (one declaring no type outside a body is drawn again),
//  else the file's end, in any file. The types are those and the extensions declared at file
//  scope or among such members, outside every record and every `#if`
//  clause, so no record's body holds the new function. The
//  function is `func pbtAppended<n>() {}`, on a line of its own, `<n>`
//  the first number whose name the file doesn't hold. The generator
//  checks that the file then parses to its tokens and the function's.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import SwiftSyntax

/// Generators of a uniquely named function appended to a corpus file.
enum AppendGen {
    /// The start of the function's name.
    static let stem = "pbtAppended"
    /// The largest place index drawn, taken modulo a file's count of
    /// member blocks (assumed: past any fixture file's count).
    static let largestPick = 65_535
    /// The draws, out of `placeDraws`, that append to a type's members
    /// (assumed: three in four, so a case moves later records often
    /// enough for P4.11's ranges; a function at the file's end moves
    /// nothing, and most fixture files declare no type).
    static let memberDraws = 1...3
    /// The draws a place is chosen from: 0 appends at the file's end.
    static let placeDraws = 0...3

    /// What the meta-test and P4.11's tally count for each place.
    static let placeLabels: [AppendSite.Place: String] = [
        .fileEnd: "appended at the file's end", .members: "appended to a type's members"
    ]

    /// A file of `corpus`, which must not be empty, and a function
    /// appended at one of its places: for a type's members, a file whose
    /// tokens hold a type's or an extension's keyword.
    static func cases(in corpus: [CorpusSource]) -> Generator<AppendCase, AnySequence<Any>> {
        let typed = corpus.indices.filter { declaresTypes(corpus[$0]) }
        let members = typed.isEmpty ? Array(corpus.indices) : typed
        return zip(
            Gen<Int>.value(in: corpus.indices),
            Gen<Int>.value(in: members.indices),
            Gen<Int>.value(in: placeDraws),
            Gen<Int>.value(in: 0...largestPick)
        )
        .compactMap { index, typedIndex, place, pick in
            let inMembers = memberDraws.contains(place)
            let file = inMembers ? members[typedIndex] : index
            return AppendCase(source: corpus[file], fileIndex: file, inMembers: inMembers, pick: pick)
        }
        .eraseToAny()
    }

    /// Whether `source`'s tokens hold `struct`, `class`, `enum`, `actor`,
    /// `protocol` or `extension`: a cheap filter for files that may
    /// declare a type, which `AppendCase` confirms.
    static func declaresTypes(_ source: CorpusSource) -> Bool {
        let keywords: Set<TokenKind> = [
            .keyword(.struct), .keyword(.class), .keyword(.enum), .keyword(.actor), .keyword(.protocol),
            .keyword(.extension)
        ]
        return source.shape.tokens.contains { keywords.contains($0.kind) }
    }

    /// The places of `source` a function can be appended at, in order: the
    /// end of each type's or extension's members, then the file's end.
    static func sites(in source: CorpusSource) -> [AppendSite] {
        guard let file = ParsedFileHarness.decoded(source.data, path: source.path) else {
            return []
        }
        let tokens = Array(file.tree.tokens(viewMode: .all))
        let indices = Dictionary(uniqueKeysWithValues: tokens.enumerated().map { ($1.id, $0) })
        let braces = WrapGen.declarations(in: file.tree.statements).compactMap { declaration in
            declaration.asProtocol(DeclGroupSyntax.self)?.memberBlock.rightBrace
        }
        let members = braces.compactMap { brace -> AppendSite? in
            guard brace.presence == .present, let token = indices[brace.id] else {
                return nil
            }
            let offset = brace.positionAfterSkippingLeadingTrivia.utf8Offset + source.markLength
            return AppendSite(place: .members, offset: offset, token: token, position: source.position(of: offset))
        }
        let end = AppendSite(
            place: .fileEnd,
            offset: source.bytes.count,
            token: tokens.count - 1,
            position: source.position(of: source.bytes.count)
        )
        return members + [end]
    }

    /// The function's name in `source`: the stem and the first number
    /// from 0 whose name the file's bytes don't hold.
    static func name(in source: CorpusSource) -> String {
        let text = String(bytes: source.bytes, encoding: .utf8) ?? ""
        var number = 0
        while text.contains(stem + String(number)) {
            number += 1
        }
        return stem + String(number)
    }

    /// The text appended: the function on a line of its own.
    static func text(named name: String) -> String {
        "\nfunc \(name)() {}\n"
    }

    /// Whether `bytes`, `source`'s with the function `name` inserted at
    /// `site`, parse to `source`'s tokens with the function's before token
    /// `site.token`, and with no more errors than `source`.
    static func addsOnlyTheFunction(
        _ bytes: [UInt8],
        named name: String,
        at site: AppendSite,
        in source: CorpusSource
    ) -> Bool {
        guard let file = ParsedFileHarness.decoded(Data(bytes), path: source.path),
              let original = ParsedFileHarness.decoded(source.data, path: source.path),
              file.tree.hasError == false || original.tree.hasError else {
            return false
        }
        let texts = source.shape.tokens.map(\.text)
        let expected = texts[..<site.token] + ["func", name, "(", ")", "{", "}"] + texts[site.token...]
        return SyntaxShape(of: file.tree).tokens.map(\.text) == Array(expected)
    }

    /// The classes `append` falls in, for the meta-test and P4.11's tally:
    /// its place.
    static func labels(of append: AppendCase) -> [String] {
        [placeLabels[append.site.place, default: "\(append.site.place)"]]
    }
}
