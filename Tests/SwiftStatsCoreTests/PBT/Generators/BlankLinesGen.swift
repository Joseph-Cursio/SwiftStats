//
//  BlankLinesGen.swift
//  SwiftStatsCoreTests
//
//  Blank lines inserted above one line of a real file, for P4.2 (design
//  §4.2): a corpus file, drawn by its index, and one blank lines edit
//  (`TriviaEdit.Kind.blankLines`): one to four line feeds at the start of
//  a token's line, so above line L. The reparse filters it as it filters
//  P4.1's edits (`TriviaEditGen.keptIndices(of:in:)`): line feeds at the
//  start of a line inside a multi-line string literal change a segment,
//  so the edit is refused there and the file is left as it was. Few
//  fixture files hold top-level statements or start with a byte order
//  mark, and few lines start right below the end of a body, so a quarter
//  of the cases each go to such a file, above line 1 of a marked file,
//  and right below a body's closing brace (design D14), where the
//  statement, line-1 and record-end clauses of P4.2 can fail.
//

import PropertyBased
@testable import SwiftStatsCore
import SwiftSyntax

/// Generators of blank lines inserted above one line of a corpus file.
enum BlankLinesGen {
    /// Where a case's blank lines go.
    enum Place: Hashable, Sendable, CaseIterable {
        /// Above any token's line of any file.
        case anywhere
        /// Above the line right below a body's closing brace, where a
        /// record ends.
        case belowBody
        /// Above line 1 of a file starting with a byte order mark.
        case markedFirstLine
        /// Above any token's line of a file with a file-scope statement.
        case statementFile
    }

    /// What a corpus file offers the places: whether it holds a file-scope
    /// statement, and the tokens first on the line right below a body's
    /// closing brace. Read from the parse, not from the collector, so a
    /// defect of the collector can't hide the files and lines that show it.
    struct Facts: Sendable {
        /// Whether the file holds a file-scope statement, a file-scope
        /// macro expansion not counted (`holdsStatement(_:)`).
        let hasStatement: Bool
        /// The indices in the file's `tokenStarts` of the tokens first on
        /// the line right below a body's closing brace, ascending.
        let belowBodies: [Int]
    }

    /// What the meta-test and P4.2's tally count when the reparse kept the
    /// blank lines.
    static let kept = "blank lines kept"
    /// What they count when it refused them.
    static let refused = "blank lines refused"
    /// What they count when the blank lines go above line 1 of a file
    /// starting with a byte order mark, whose line-1 columns count it.
    static let aboveMarkedLine = "blank lines above a marked line 1"

    /// A file of `corpus`, which must not be empty, and blank lines drawn
    /// for it, filtered by the reparse: a quarter of the cases each in any
    /// file, in a file with a file-scope statement, above line 1 of a
    /// marked file, and right below a body's closing brace; a place the
    /// corpus has none of falls back to any file.
    static func cases(in corpus: [CorpusSource]) -> Generator<TriviaCase, AnySequence<Any>> {
        let facts = corpus.map(facts(of:))
        let statementFiles = corpus.indices.filter { facts[$0].hasStatement }
        let markedFiles = corpus.indices.filter { corpus[$0].markLength > 0 }
        return zip(
            Pick.element(of: Place.allCases),
            Gen<Int>.value(in: corpus.indices),
            Gen<Int>.value(in: 0...TriviaEditGen.largestToken),
            Gen<Int>.value(in: TriviaEditGen.amounts)
        )
        .map { place, index, token, amount in
            var file = index
            var anchor = token
            let below = facts[index].belowBodies
            switch place {
            case .anywhere:
                break

            case .statementFile where statementFiles.isEmpty == false:
                file = statementFiles[index % statementFiles.count]

            case .markedFirstLine where markedFiles.isEmpty == false:
                file = markedFiles[index % markedFiles.count]
                anchor = 0

            case .belowBody where below.isEmpty == false:
                anchor = below[token % below.count]

            default:
                break
            }
            let edit = TriviaEdit(kind: .blankLines, token: anchor, amount: amount, span: 1, variant: 0, aim: .anywhere)
            return TriviaCase(source: corpus[file], fileIndex: file, drawn: [edit])
        }
        .eraseToAny()
    }

    /// What `source` offers the places; nothing when it doesn't decode.
    static func facts(of source: CorpusSource) -> Facts {
        guard let file = ParsedFileHarness.decoded(source.data, path: source.path) else {
            return Facts(hasStatement: false, belowBodies: [])
        }
        var firstOnLine: [Int: Int] = [:]
        for (index, start) in source.tokenStarts.enumerated() where firstOnLine[source.lineIndex(at: start)] == nil {
            firstOnLine[source.lineIndex(at: start)] = index
        }
        let closingLines = zip(file.tree.tokens(viewMode: .sourceAccurate), source.tokenStarts)
            .filter { closesBody($0.0) }
            .map { source.lineIndex(at: $0.1) }
        return Facts(
            hasStatement: holdsStatement(file.tree.statements),
            belowBodies: Set(closingLines.compactMap { firstOnLine[$0 + 1] }).sorted()
        )
    }

    /// Whether `token` closes a body a record holds: the code block of a
    /// function, initialiser, deinitialiser or accessor, or the accessor
    /// block of a subscript or a computed property.
    static func closesBody(_ token: TokenSyntax) -> Bool {
        guard token.tokenKind == .rightBrace, let block = token.parent else {
            return false
        }
        if block.is(AccessorBlockSyntax.self) {
            return true
        }
        guard block.is(CodeBlockSyntax.self), let owner = block.parent else {
            return false
        }
        return owner.is(FunctionDeclSyntax.self)
            || owner.is(InitializerDeclSyntax.self)
            || owner.is(DeinitializerDeclSyntax.self)
            || owner.is(AccessorDeclSyntax.self)
    }

    /// Whether `items` hold a statement P4.2's statement clause compares,
    /// looking into the clauses of an `#if`: an item that isn't a
    /// declaration, other than a freestanding macro expansion (`#warning`,
    /// `#Preview { … }`), which parses as an expression but is a compile-time
    /// directive or a declaration, not code that runs, so a top-level-code
    /// record (PRD §6.1a) doesn't span it. A file whose only such item is a
    /// `#warning` has no statement lines to compare.
    static func holdsStatement(_ items: CodeBlockItemListSyntax) -> Bool {
        items.contains { item in
            if case .expr(let expression) = item.item {
                return expression.is(MacroExpansionExprSyntax.self) == false
            }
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

    /// The line, from 1, that `trivia`'s blank lines go above in `source`,
    /// its file.
    static func line(of trivia: TriviaCase, in source: CorpusSource) -> Int {
        guard let edit = trivia.drawn.first else {
            return 1
        }
        return TriviaEditor.anchor(of: edit, in: source).line + 1
    }

    /// How many blank lines `trivia` inserted: the amount drawn when the
    /// reparse kept the edit, else none.
    static func added(by trivia: TriviaCase) -> Int {
        trivia.kept.first?.amount ?? 0
    }

    /// The classes `trivia`, whose file is `source`, falls in, for the
    /// meta-test and P4.2's tally: whether the reparse kept the blank
    /// lines, and whether they go above a marked line 1.
    static func labels(of trivia: TriviaCase, in source: CorpusSource) -> [String] {
        var labels = [trivia.kept.isEmpty ? refused : kept]
        if trivia.kept.isEmpty == false, trivia.hasByteOrderMark, line(of: trivia, in: source) == 1 {
            labels.append(aboveMarkedLine)
        }
        return labels.sorted()
    }
}
