//
//  SiteGap.swift
//  SwiftStatsCoreTests
//
//  What a drawn world puts between two tokens of a `SiteSnippet`: nothing,
//  a blank, a line break or a comment. The comments hold names of the
//  snippets' pool, so a class read from the text and not from the tree
//  would see them. Not every joint takes every style: where a line break
//  may not go, neither may a line comment, and where two words or operators
//  would join, every style has a blank or a line break at both ends.
//

/// A style of gap.
enum SiteGap: String, Sendable, CaseIterable {
    /// Nothing.
    case absent
    /// A block comment.
    case block
    /// A carriage return alone.
    case carriage
    /// A line comment and its line feed.
    case comment
    /// A line feed.
    case feed
    /// A block comment inside a block comment.
    case nested
    /// A carriage return and a line feed.
    case pair
    /// A space.
    case space
    /// A tab.
    case tab

    /// The styles without a line break.
    static let onOneLine: [Self] = [.absent, .block, .nested, .space, .tab]

    /// The gap's text.
    private var text: String {
        switch self {
        case .absent:
            ""

        case .block:
            "/* Shop.Inner() */"

        case .carriage:
            "\r"

        case .comment:
            "// Outer.Shop\n"

        case .feed:
            "\n"

        case .nested:
            "/* Outer /* Shop */ Inner */"

        case .pair:
            "\r\n"

        case .space:
            " "

        case .tab:
            "\t"
        }
    }

    /// The styles that may stand at `joint`.
    static func styles(at joint: SiteJoint) -> [Self] {
        joint == .sameLine ? onOneLine : allCases
    }

    /// The gap's text at `joint`.
    func text(at joint: SiteJoint) -> String {
        guard joint == .spaced else {
            return text
        }
        switch self {
        case .absent:
            return joint.least

        case .block, .nested:
            return " \(text) "

        case .comment:
            return " \(text)"

        case .carriage, .feed, .pair, .space, .tab:
            return text
        }
    }
}
