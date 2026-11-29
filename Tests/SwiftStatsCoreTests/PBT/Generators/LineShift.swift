//
//  LineShift.swift
//  SwiftStatsCoreTests
//
//  Where a position goes when blank lines are inserted above a line, for
//  P4.2 (design §4.2), stated from the PRD rather than from the
//  collector: `added` line feeds at the start of line `line` move every
//  position on that line or below it down by `added` lines, keep its
//  column, and leave the lines above alone; except that a line-1 column
//  counts a byte order mark's bytes (PRD §6.1: the compiler counts them
//  on line 1 alone), so a position that moves off line 1 of a marked file
//  loses the mark's length from its column. A run of lines that the blank
//  lines split, such as a statement starting above line `line` and
//  ending on or below it, gains them: its first line stays and its last
//  moves.
//

@testable import SwiftStatsCore

/// Where positions go when blank lines are inserted above a line.
struct LineShift: Sendable {
    /// The line, from 1, the blank lines go above.
    let line: Int
    /// How many blank lines go there.
    let added: Int
    /// The length of the byte order mark the file starts with: 3, or 0
    /// for none.
    let markLength: Int

    /// Where `position` goes.
    func moved(_ position: SourcePosition) -> SourcePosition {
        guard added > 0, position.line >= line else {
            return position
        }
        let column = position.line == 1 ? position.column - markLength : position.column
        return SourcePosition(line: position.line + added, column: column)
    }

    /// Where `span` goes, end by end.
    func moved(_ span: SourceSpan) -> SourceSpan {
        SourceSpan(start: moved(span.start), end: moved(span.end))
    }

    /// Where the line `number`, from 1, goes.
    func moved(line number: Int) -> Int {
        number >= line ? number + added : number
    }

    /// The lines the run `lines`, from 1, spans afterwards, end by end: the
    /// inserted lines too when it starts above `line` and ends on or
    /// below it.
    func moved(lines: ClosedRange<Int>) -> ClosedRange<Int> {
        moved(line: lines.lowerBound)...moved(line: lines.upperBound)
    }
}
