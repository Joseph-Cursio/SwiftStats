//
//  MadeUpLines.swift
//  SwiftStatsCore
//
//  The line numbers a file's `#sourceLocation(file:line:)` directives give
//  the code after them, up to the next directive or the file's end. The
//  compiler prints a type-check time at such a line, but with the file's
//  real path, so nothing says whether it means that line of the file or the
//  code the directive numbered (issue 146). A directive that gives the next
//  line its real number, as generated code can end a piece from another file
//  with, makes up none.
//

import SwiftSyntax

/// Finds the made-up line numbers in a file.
final class MadeUpLines: SyntaxVisitor {
    /// A directive: the line after it, and the number it gives that line,
    /// nil when it gives none (`#sourceLocation()`).
    private struct Directive {
        /// The line it starts on.
        let start: Int
        /// The first line it numbers.
        let next: Int
        /// The number it gives that line.
        let number: Int?
    }

    /// How a directive starts: a file without the text is not walked.
    private static let keyword = "#sourceLocation"

    /// The directives found so far, in source order.
    private var directives: [Directive] = []
    /// Tells the lines of positions.
    private let converter: SourceLocationConverter

    /// A finder in the file `converter` reads.
    private init(converter: SourceLocationConverter) {
        self.converter = converter
        super.init(viewMode: .sourceAccurate)
    }

    /// The ranges of line numbers the directives of each of `files` that has
    /// any give, by its path.
    static func ranges(of files: [ParsedFile]) -> [String: [ClosedRange<Int>]] {
        files.reduce(into: [:]) { ranges, file in
            let found = Self.ranges(in: file)
            if found.isEmpty == false {
                ranges[file.path] = found
            }
        }
    }

    /// The ranges of line numbers the directives of `file` give, in source
    /// order, those that are the lines' real numbers left out.
    static func ranges(in file: ParsedFile) -> [ClosedRange<Int>] {
        guard file.source.contains(keyword) else {
            return []
        }
        let finder = Self(converter: SourceLocationConverter(fileName: file.path, tree: file.tree))
        finder.walk(file.tree)
        let last = finder.converter.location(for: file.tree.endPosition)
        // After a final newline there is no further line.
        let ends = finder.directives.dropFirst().map(\.start) + [last.column == 1 ? last.line : last.line + 1]
        return zip(finder.directives, ends).compactMap { directive, end in
            guard let number = directive.number, number != directive.next, directive.next < end else {
                return nil
            }
            let (highest, overflow) = number.addingReportingOverflow(end - directive.next - 1)
            return number...(overflow ? Int.max : highest)
        }
    }

    override func visit(_ node: PoundSourceLocationSyntax) -> SyntaxVisitorContinueKind {
        directives.append(Directive(
            start: converter.location(for: node.positionAfterSkippingLeadingTrivia).line,
            next: converter.location(for: node.endPositionBeforeTrailingTrivia).line + 1,
            number: node.arguments.flatMap { Int($0.lineNumber.text.filter { $0 != "_" }) }
        ))
        return .skipChildren
    }

    deinit {
        // Nothing to release beyond stored properties.
    }
}
