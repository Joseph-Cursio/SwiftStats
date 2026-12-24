//
//  MacroOrigins.swift
//  SwiftStatsCore
//
//  Finds the code a macro was given from the place the compiler says its
//  expansion originates at (`MacroCopies` says where that is), and where in
//  that code the expansion got a line it repeats (`ExpansionExcerpt`).
//

import SwiftSyntax

/// One file's code, by where macro expansions originate in it.
struct MacroOrigins {
    /// The file's tree.
    private let tree: SourceFileSyntax
    /// Converts between the tree's positions and lines and columns.
    private let converter: SourceLocationConverter
    /// What the compiler's line-1 columns add for a byte order mark.
    private let firstLineOffset: Int

    /// The origins in `file`.
    init(_ file: ParsedFile) {
        tree = file.tree
        converter = SourceLocationConverter(fileName: file.path, tree: file.tree)
        firstLineOffset = file.hasByteOrderMark ? ParsedFile.byteOrderMarkLength : 0
    }

    /// Whether a macro may be attached to `declaration`: it has an
    /// attribute, or the type it is a member of does, whose macro may put
    /// one on it.
    private static func mayHaveMacro(_ declaration: Syntax) -> Bool {
        // A local declaration, in any body or closure, is in a list of code.
        let block = sequence(first: declaration, next: \.parent)
            .first { $0.is(MemberBlockSyntax.self) || $0.is(CodeBlockItemListSyntax.self) }
        let type = block?.as(MemberBlockSyntax.self)?.parent
        return [declaration, type].contains { node in
            node?.asProtocol((any WithAttributesSyntax).self)?.attributes.isEmpty == false
        }
    }

    /// The property whose accessors `brace` opens; nil for any other token.
    private static func property(openedBy brace: Syntax?) -> Syntax? {
        guard let brace, brace.as(TokenSyntax.self)?.tokenKind == .leftBrace,
              brace.parent?.is(AccessorBlockSyntax.self) == true else {
            return nil
        }
        return sequence(first: brace, next: \.parent).first { $0.is(DeclSyntax.self) }
    }

    /// The range of the code given to the macro whose expansion originates
    /// at `origin`; nil when no code fits. Just past the brace that opens a
    /// property's accessors it is the property, whose accessors follow.
    /// Elsewhere up to three pieces of code can fit, each in the next: the
    /// call that ends there, the declaration that ends there, and the type
    /// whose closing brace is there. The macro's name doesn't tell which,
    /// since an expansion can hold further uses of macros, printed with its
    /// own origin: the copy a peer macro makes of
    /// `var a = #first(b) + #second(c)` holds a `#first` that originates
    /// where `#second(c)` ends. So it is the widest of them a macro may be
    /// attached to, else the call, else the widest: a macro that adds an
    /// extension to a type in others originates where the outermost ends.
    func code(givenToMacroAt origin: SourcePosition) -> Range<SourcePosition>? {
        given(toMacroAt: origin).map { code in
            place(of: code.positionAfterSkippingLeadingTrivia)..<place(of: code.endPositionBeforeTrailingTrivia)
        }
    }

    /// The text of the code given to the macro whose expansion originates
    /// at `origin`, without its white space and what is around it; nil when
    /// no code fits.
    func text(givenToMacroAt origin: SourcePosition) -> SquashedCode? {
        given(toMacroAt: origin).map { SquashedCode($0) }
    }

    /// Where the code of `excerpt`, with a diagnostic at `column` of its
    /// line, is in `given`, the text a macro was given: each place it was
    /// written at, in order.
    ///
    /// White space aside, an expansion repeats code as it was, so the
    /// excerpt's lines are looked for together, then, when they aren't
    /// there, the diagnostic's alone. A diagnostic is never in a comment,
    /// so a copy of the code in one is left out.
    func positions(of excerpt: ExpansionExcerpt, column: Int, in given: SquashedCode) -> [SourcePosition] {
        let line = excerpt.lines[excerpt.index]
        let ahead = SquashedCode(line.utf8.prefix(max(0, column - 1))).bytes.count
        let before = SquashedCode(excerpt.lines[..<excerpt.index].joined(separator: "\n").utf8).bytes.count
        let searches = [(excerpt.lines.joined(separator: "\n"), before + ahead), (line, ahead)]
        return searches.lazy
            .map { text, skipped in
                let part = SquashedCode(text.utf8)
                let starts = skipped < part.bytes.count ? given.starts(of: part) : []
                return starts.map { $0 + skipped }
                    .filter { given.commented[$0] == false }
                    .map { place(of: AbsolutePosition(utf8Offset: given.offsets[$0])) }
            }
            .first { $0.isEmpty == false } ?? []
    }

    /// The code given to the macro whose expansion originates at `origin`
    /// (`code(givenToMacroAt:)` says which); nil when no code fits.
    private func given(toMacroAt origin: SourcePosition) -> Syntax? {
        guard let point = position(of: origin) else {
            return nil
        }
        let ending = nodes(endingAt: point)
        let declared = [type(closingAt: point), ending.first { $0.is(DeclSyntax.self) }].compactMap(\.self)
        return Self.property(openedBy: ending.first)
            ?? declared.first(where: Self.mayHaveMacro)
            ?? ending.first { $0.asProtocol((any FreestandingMacroExpansionSyntax).self) != nil }
            ?? declared.first
    }

    /// The nodes whose text ends at `point`, innermost first.
    private func nodes(endingAt point: AbsolutePosition) -> [Syntax] {
        guard point > tree.position, point <= tree.endPosition,
              let last = tree.token(at: AbsolutePosition(utf8Offset: point.utf8Offset - 1)) else {
            return []
        }
        return Array(sequence(first: Syntax(last), next: \.parent).prefix { node in
            node.endPositionBeforeTrailingTrivia == point
        })
    }

    /// The type whose members' closing brace is at `point`.
    private func type(closingAt point: AbsolutePosition) -> Syntax? {
        guard point < tree.endPosition, let brace = tree.token(at: point), brace.tokenKind == .rightBrace,
              brace.positionAfterSkippingLeadingTrivia == point,
              let members = brace.parent?.as(MemberBlockSyntax.self) else {
            return nil
        }
        return members.parent
    }

    /// The tree's position at the compiler's `place`; nil when the file has
    /// no such place.
    private func position(of place: SourcePosition) -> AbsolutePosition? {
        guard place.line > 0 else {
            return nil
        }
        let column = place.line == 1 ? place.column - firstLineOffset : place.column
        guard column > 0 else {
            return nil
        }
        let point = converter.position(ofLine: place.line, column: column)
        let back = converter.location(for: point)
        return back.line == place.line && back.column == column ? point : nil
    }

    /// The place the compiler gives the tree's `position`.
    private func place(of position: AbsolutePosition) -> SourcePosition {
        let location = converter.location(for: position)
        let offset = location.line == 1 ? firstLineOffset : 0
        return SourcePosition(line: location.line, column: location.column + offset)
    }
}
