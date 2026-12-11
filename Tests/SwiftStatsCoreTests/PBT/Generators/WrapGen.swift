//
//  WrapGen.swift
//  SwiftStatsCoreTests
//
//  One declaration of a real file wrapped in `#if PBT_WRAPPED … #endif`,
//  for P4.9 (design §4.2): a corpus file and one of its declarations at
//  file scope or among a type's or an extension's members, outside every
//  record and every `#if` clause, that holds a record. Half the draws
//  take any file, by its index, and any declaration of it; the other half
//  take one of the declarations, listed when the generator is built, that
//  hold a record with a file-scoped key, whose condition goes before the
//  file segment. Drawn uniformly, those come up about one draw in 170 (6
//  of the fixtures' declarations, in 3 of the 122 files with a case). The
//  wrap rules keep the declarations whose wrapped keys PRD §6.1 spells
//  without the collector's own algorithm (assumed bounds, each pinned by
//  an example): no `#if` condition already sits between the file and a
//  wrapped record's own declaration (a wrapped record's key up to its
//  first ` / ` or ` @ ` holds no ` #if `), since the collector would join
//  the two conditions with `&&`; and no record outside the declaration
//  shares that part of a wrapped record's key, since two declarations
//  with one key share the sibling numbers of what is nested in them. The
//  clause goes on lines of its own: a line feed, `#if PBT_WRAPPED` and a
//  line feed before the declaration's first byte, a line feed, `#endif`
//  and a line feed after its last. The generator checks that the wrapped
//  file parses to the original's tokens and those three.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import SwiftSyntax

/// Generators of one declaration of a corpus file, wrapped in an `#if` clause.
enum WrapGen {
    /// The condition the clause tests: a flag no fixture sets.
    static let flag = "PBT_WRAPPED"
    /// What goes before the declaration.
    static let opening = "\n#if \(flag)\n"
    /// What goes after it.
    static let closing = "\n#endif\n"
    /// The largest declaration index drawn, taken modulo a file's count of
    /// declarations the rules allow (assumed: past any fixture file's
    /// count, so the index falls about evenly over them).
    static let largestPick = 65_535
    /// The markers that end the part of a key its own declaration writes:
    /// a nested record's separator and a file segment's.
    static let segmentEnds = [" / ", " @ "]
    /// The marker of a file segment.
    static let fileSegment = " @ "
    /// The draws, out of `branchDraws`, that take a declaration holding a
    /// file-scoped key (assumed: one in two, so P4.9 can require that
    /// class in its 100 runs, design D14: `(1 - 0.5)^100`, about
    /// 8 * 10^-31).
    static let fileScopedDraws = 1...1
    /// The draws a branch is chosen from: 0 takes any file.
    static let branchDraws = 0...1

    /// A file of `corpus`, which must hold some file with a declaration
    /// the rules allow, and one such declaration of it, wrapped: half the
    /// time one of `fileScopedSites(in:)`, when it lists any.
    static func cases(in corpus: [CorpusSource]) -> Generator<WrapCase, AnySequence<Any>> {
        let scoped = fileScopedSites(in: corpus)
        return zip(
            Gen<Int>.value(in: corpus.indices),
            Gen<Int>.value(in: 0...largestPick),
            Gen<Int>.value(in: branchDraws),
            Gen<Int>.value(in: 0...largestPick)
        )
        .compactMap { index, pick, branch, scopedPick in
            guard fileScopedDraws.contains(branch), scoped.isEmpty == false else {
                return WrapCase(source: corpus[index], fileIndex: index, pick: pick)
            }
            let chosen = scoped[scopedPick % scoped.count]
            return WrapCase(source: corpus[chosen.file], fileIndex: chosen.file, pick: chosen.site)
        }
        .eraseToAny()
    }

    /// The declarations of `corpus` the rules allow that hold a record
    /// with a file-scoped key, as file indices and indices among the
    /// file's `sites(in:)`, in order. Only files whose tokens hold
    /// `private` or `fileprivate` are read: a key gets a file segment only
    /// from such a declaration or one inside it (PRD §6.1), and reading
    /// every fixture file's sites takes about 0.7 s, those files' 0.03 s
    /// (measured at step 19).
    static func fileScopedSites(in corpus: [CorpusSource]) -> [(file: Int, site: Int)] {
        let keywords: Set<TokenKind> = [.keyword(.private), .keyword(.fileprivate)]
        return corpus.indices
            .filter { index in corpus[index].shape.tokens.contains { keywords.contains($0.kind) } }
            .flatMap { index -> [(file: Int, site: Int)] in
                let source = corpus[index]
                guard let file = ParsedFileHarness.decoded(source.data, path: source.path) else {
                    return []
                }
                let records = FunctionCollector.collect(file.tree, context: FunctionIdentityPBT.context(of: file))
                return sites(in: source).enumerated().compactMap { siteIndex, site in
                    let scoped = wrapped(by: site, in: records).contains { $0.key.contains(fileSegment) }
                    return scoped ? (file: index, site: siteIndex) : nil
                }
            }
    }

    /// The part of `key` its root declaration writes, with the module and
    /// type path before it: up to its first ` / ` or ` @ `, or all of it.
    static func ownSegment(of key: String) -> Substring {
        let ends = segmentEnds.compactMap { key.range(of: $0)?.lowerBound }
        return key[..<(ends.min() ?? key.endIndex)]
    }

    /// The declarations of `source` the wrap rules allow, in order.
    static func sites(in source: CorpusSource) -> [WrapSite] {
        guard let file = ParsedFileHarness.decoded(source.data, path: source.path) else {
            return []
        }
        let records = FunctionCollector.collect(file.tree, context: FunctionIdentityPBT.context(of: file))
        return candidates(in: source).filter { isAllowed($0, records: records) }
    }

    /// The declarations of `source` at file scope and among members,
    /// outside `#if` clauses, in order, before the rules about records.
    static func candidates(in source: CorpusSource) -> [WrapSite] {
        guard let file = ParsedFileHarness.decoded(source.data, path: source.path) else {
            return []
        }
        let tokens = Array(file.tree.tokens(viewMode: .all))
        let indices = Dictionary(uniqueKeysWithValues: tokens.enumerated().map { ($1.id, $0) })
        return declarations(in: file.tree.statements).compactMap { declaration in
            guard let first = declaration.firstToken(viewMode: .all).flatMap({ indices[$0.id] }),
                  let last = declaration.lastToken(viewMode: .all).flatMap({ indices[$0.id] }) else {
                return nil
            }
            let start = declaration.positionAfterSkippingLeadingTrivia.utf8Offset + source.markLength
            let end = declaration.endPositionBeforeTrailingTrivia.utf8Offset + source.markLength
            return WrapSite(
                start: start,
                end: end,
                firstToken: first,
                endToken: last + 1,
                span: SourceSpan(start: source.position(of: start), end: source.position(of: end - 1)),
                kind: kind(of: declaration)
            )
        }
    }

    /// The declarations of `items`, a file's statements, at file scope and
    /// among the members of every type and extension they declare, in
    /// order, outside `#if` clauses.
    static func declarations(in items: CodeBlockItemListSyntax) -> [DeclSyntax] {
        items.flatMap { item -> [DeclSyntax] in
            guard case .decl(let declaration) = item.item else {
                return []
            }
            return [declaration] + members(of: declaration)
        }
    }

    /// The declarations among `declaration`'s members, and theirs, in order,
    /// outside `#if` clauses; none when it declares no type or extension.
    static func members(of declaration: DeclSyntax) -> [DeclSyntax] {
        guard let group = declaration.asProtocol(DeclGroupSyntax.self) else {
            return []
        }
        return group.memberBlock.members.flatMap { member in
            [member.decl] + members(of: member.decl)
        }
    }

    /// The kind `declaration` is, as `WrapSite.kind` names it.
    static func kind(of declaration: DeclSyntax) -> String {
        let kinds: [(SyntaxKind, String)] = [
            (.functionDecl, "func"), (.initializerDecl, "init"), (.deinitializerDecl, "deinit"),
            (.subscriptDecl, "subscript"), (.variableDecl, "var"), (.structDecl, "struct"),
            (.classDecl, "class"), (.enumDecl, "enum"), (.actorDecl, "actor"), (.protocolDecl, "protocol"),
            (.extensionDecl, "extension")
        ]
        return kinds.first { $0.0 == declaration.kind }?.1 ?? "other"
    }

    /// The records of `records` that lie in `site`'s declaration.
    static func wrapped(by site: WrapSite, in records: [FunctionRecord]) -> [FunctionRecord] {
        records.filter { site.span.contains($0.range) }
    }

    /// Whether the wrap rules allow `site` in a file whose records are
    /// `records`: some record lies in it, no wrapped record's own segment
    /// holds an `#if` condition, and no record outside it shares a
    /// wrapped record's own segment.
    static func isAllowed(_ site: WrapSite, records: [FunctionRecord]) -> Bool {
        let inside = wrapped(by: site, in: records)
        let outside = records.filter { site.span.contains($0.range) == false }
        let segments = Set(inside.map { ownSegment(of: $0.key) })
        return inside.isEmpty == false
            && segments.contains { $0.contains(" #if ") } == false
            && outside.contains { segments.contains(ownSegment(of: $0.key)) } == false
    }

    /// `source`'s bytes with the declaration at `site` wrapped.
    static func edited(_ source: CorpusSource, at site: WrapSite) -> [UInt8] {
        Array(source.bytes[..<site.start]) + Array(opening.utf8)
            + Array(source.bytes[site.start..<site.end]) + Array(closing.utf8)
            + Array(source.bytes[site.end...])
    }

    /// Whether `bytes`, `source`'s with the declaration at `site` wrapped,
    /// parse to `source`'s tokens with `#if`, the flag and `#endif` added
    /// around the declaration's, and with no more errors than `source`.
    static func addsOnlyTheClause(_ bytes: [UInt8], at site: WrapSite, in source: CorpusSource) -> Bool {
        guard let file = ParsedFileHarness.decoded(Data(bytes), path: source.path),
              let original = ParsedFileHarness.decoded(source.data, path: source.path),
              file.tree.hasError == false || original.tree.hasError else {
            return false
        }
        let texts = source.shape.tokens.map(\.text)
        let expected = texts[..<site.firstToken] + ["#if", flag] + texts[site.firstToken..<site.endToken] + ["#endif"]
            + texts[site.endToken...]
        return SyntaxShape(of: file.tree).tokens.map(\.text) == Array(expected)
    }
}
