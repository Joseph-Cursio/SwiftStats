//
//  MarkdownTable.swift
//  SwiftStatsCore
//
//  A GitHub-flavoured Markdown table, for reports and diffs. A cell's
//  pipes are escaped as `\|` and its line breaks written as `<br>`, so it
//  stays in one column of one row (design B13, decided U15). Nothing else
//  is escaped, backslashes included: GFM's table step takes every `\|` as
//  a pipe inside a cell, whatever comes before it, and drops just that
//  backslash before reading the cell, as cmark-gfm does. So the table
//  step gives back the cell as written, and a code span in it shows its
//  text exactly. Escaping a backslash before a pipe as well would add a
//  backslash to such a span. Outside code spans a cell is read as Markdown,
//  like any report text, so a written `\|` there shows as a pipe.
//

/// Builds a Markdown table.
struct MarkdownTable {
    /// The header row.
    let header: [String]
    /// The body rows.
    var rows: [[String]] = []

    /// `cell` with each pipe escaped as `\|` and line breaks as `<br>`, so
    /// it stays in one column of one row and reads back as written.
    private static func escape(_ cell: String) -> String {
        cell.replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\r\n", with: "<br>")
            .replacingOccurrences(of: "\n", with: "<br>")
            .replacingOccurrences(of: "\r", with: "<br>")
    }

    /// The table's lines, or a single line saying `empty` when there are no rows.
    func lines(empty: String) -> [String] {
        guard rows.isEmpty == false else {
            return [empty]
        }
        let separator = header.map { _ in "---" }
        return ([header, separator] + rows).map { cells in
            "| " + cells.map(Self.escape).joined(separator: " | ") + " |"
        }
    }
}
