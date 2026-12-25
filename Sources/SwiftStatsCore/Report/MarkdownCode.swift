//
//  MarkdownCode.swift
//  SwiftStatsCore
//
//  Code spans for the Markdown reports (design B13, decided U15). A span
//  is fenced with one more backtick than the longest run of backticks in
//  its text, so a key holding an escaped identifier (`default`) stays one
//  span. It is padded with a space on each side when the text begins or
//  ends with a backtick, or begins and ends with a space and isn't all
//  spaces, since CommonMark strips one space from each side of such a
//  span. Runs and ends are read by Unicode scalar, as CommonMark reads
//  characters, so a backtick followed by a combining mark still counts.
//  Empty text can't be a code span; it prints as two backticks. Stored
//  text that reaches the reports is fenced here too: an inferred tier's
//  "calls" reason fences the callee's signature, and a collector's failure
//  or skip reason the command, display or executable it quotes. The text
//  should have no line endings, since CommonMark reads one in a span as a
//  space: keys, names, paths, USRs and signatures hold none, and a
//  command holds one only if a path or argument in it does (a `--skip`
//  regex can). Words that others wrote, where `<Int>` or `*` isn't meant
//  as Markdown, can hold them, so each line gets a span of its own: what a
//  failed tool printed, a commit's subject and a compiler's message.
//

/// Writes code spans.
enum MarkdownCode {
    /// The backtick, as CommonMark counts it.
    private static let backtick: Unicode.Scalar = "`"
    /// The space CommonMark strips from each side of a span.
    private static let space: Unicode.Scalar = " "

    /// `text` as one code span that reads back as `text`, when `text` has
    /// no line endings.
    static func span(_ text: String) -> String {
        let scalars = text.unicodeScalars
        var longest = 0
        var run = 0
        for scalar in scalars {
            run = scalar == backtick ? run + 1 : 0
            longest = max(longest, run)
        }
        let fence = String(repeating: "`", count: longest + 1)
        let padding = isPadded(scalars) ? " " : ""
        return fence + padding + text + padding + fence
    }

    /// `text` with each line that isn't empty as one code span, line
    /// breaks between them, so it shows as it was written; empty when
    /// `text` is.
    static func lines(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).map { span(String($0)) }.joined(separator: "\n")
    }

    /// Whether a span of `scalars` needs a space inside each fence: when it
    /// begins or ends with a backtick, which would join the fence, or
    /// begins and ends with a space and isn't all spaces, which would lose
    /// one space from each side.
    private static func isPadded(_ scalars: String.UnicodeScalarView) -> Bool {
        guard let first = scalars.first, let last = scalars.last else {
            return false
        }
        if first == backtick || last == backtick {
            return true
        }
        return first == space && last == space && scalars.contains { $0 != space }
    }
}
