//
//  KeptMarks.swift
//  SwiftStatsCore
//
//  The lines whose declarations their author marked as kept, with the
//  comment that turns SwiftLint's rule `unused_declaration` off for its own
//  line, the next or the previous one (M7, PRD §7.6a). outskirts reads only
//  its own comments, so it lists such a declaration as unused. The comment
//  is read as SwiftLint 0.65.1 reads it: after the command and the word for
//  the line come the names of rules, one space between them, then ` - ` and
//  a reason; a block or a doc comment doesn't count. The form that turns
//  the rule off from one line to another isn't read, nor is `all`, which
//  says nothing about this rule in particular.
//

import SwiftSyntax

/// Reads the comments that mark a declaration as kept.
enum KeptMarks {
    /// What the comment holds before the line it is about.
    private static let command = "swiftlint:disable:"
    /// How many lines below the comment the line it is about is, by the
    /// word that names it.
    private static let offsets = ["this": 0, "next": 1, "previous": -1]
    /// SwiftLint's rule for declarations nothing uses.
    private static let ruleName = "unused_declaration"
    /// What comes between the names of the rules and a reason.
    private static let reasonLead = " - "
    /// The kinds outskirts gives what lies on a declaration's line without
    /// being what the comment is about: a parameter, and an import.
    private static let otherKinds: Set = ["var.parameter", "module"]

    /// The marked lines of `file`.
    static func lines(in file: ParsedFile) -> Set<Int> {
        guard file.source.contains(ruleName) else {
            return []
        }
        let converter = SourceLocationConverter(fileName: file.path, tree: file.tree)
        var lines: Set<Int> = []
        for token in file.tree.tokens(viewMode: .sourceAccurate) {
            for (trivia, start) in [
                (token.leadingTrivia, token.position),
                (token.trailingTrivia, token.endPositionBeforeTrailingTrivia)
            ] {
                var position = start
                for piece in trivia {
                    if case .lineComment(let text) = piece, let offset = offset(of: text) {
                        lines.insert(converter.location(for: position).line + offset)
                    }
                    position += piece.sourceLength
                }
            }
        }
        return lines
    }

    /// How many lines below `comment` the line it marks is; nil when it
    /// marks none.
    private static func offset(of comment: String) -> Int? {
        guard let found = comment.firstRange(of: command) else {
            return nil
        }
        let rest = comment[found.upperBound...]
        let names = rest[..<(rest.firstRange(of: reasonLead)?.lowerBound ?? rest.endIndex)]
        let words = names.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard words.dropFirst().contains(ruleName) else {
            return nil
        }
        return words.first.flatMap { offsets[$0] }
    }

    /// Whether `entry` is a declaration on one of the marked `lines`, by
    /// file.
    static func holds(_ entry: PeripheryEntry, lines: [String: Set<Int>]) -> Bool {
        guard let file = entry.file, otherKinds.contains(entry.kind) == false else {
            return false
        }
        return lines[file]?.contains(entry.line) == true
    }
}
