//
//  SyntaxDraftModel+Spans.swift
//  SwiftStatsCoreTests
//
//  The byte spans of a drafted package's rendered lines, which decide
//  whether a declaration reference surely has a position (M7b design
//  §2.4: a reference carries a UTF-8 offset but no file, and has a
//  position only when exactly one of its source's candidate ranges, each
//  in its own file, holds that offset). The cited sections fix neither
//  the exact byte a reference's offset names nor where on its first and
//  last lines a range starts and ends, so a block in another file
//  surely can't hold a reference only when the reference's whole line
//  lies before the block's head line or after its closing line, by byte
//  offset. A block closes on the line where its braces balance; the
//  drafts' texts hold braces only as code.
//

/// The byte spans the model reads positions by.
extension SyntaxDraftModel {
    /// A file of a rendered draft, by its target's and its own place.
    private struct FileKey: Hashable {
        /// The target's place.
        let target: Int
        /// The file's place among the target's files.
        let file: Int
    }

    /// The UTF-8 offsets of every line of a rendered draft.
    struct DraftSpans {
        /// Each file's lines.
        private let texts: [FileKey: [String]]
        /// Each file's lines' first offsets.
        private let starts: [FileKey: [Int]]

        /// The spans of `rendering`'s files, its pieces placed.
        init(_ rendering: SyntaxModuleRendering) {
            var allTexts: [FileKey: [String]] = [:]
            var allStarts: [FileKey: [Int]] = [:]
            for target in 0..<rendering.draft.targetCount {
                for file in 0..<rendering.draft.fileCounts[target] {
                    let key = FileKey(target: target, file: file)
                    let lines = rendering.assembled(target: target, file: file).lines
                    allTexts[key] = lines
                    var offset = 0
                    var lineStarts: [Int] = []
                    for line in lines {
                        lineStarts.append(offset)
                        offset += line.utf8.count + 1
                    }
                    allStarts[key] = lineStarts
                }
            }
            texts = allTexts
            starts = allStarts
        }

        /// The offsets of `line`'s text, its line break left out.
        func span(of line: SyntaxModuleRendering.Line) -> Range<Int> {
            let key = FileKey(target: line.target, file: line.file)
            let start = starts[key]?[line.line - 1] ?? 0
            return start..<(start + (texts[key]?[line.line - 1].utf8.count ?? 0))
        }

        /// The line, from 1, that closes the block opened on `head`: the
        /// first from it where its braces balance.
        func closing(of head: SyntaxModuleRendering.Line) -> Int {
            let lines = texts[FileKey(target: head.target, file: head.file)] ?? []
            var depth = 0
            for number in head.line...max(head.line, lines.count) {
                let text = lines.indices.contains(number - 1) ? lines[number - 1] : ""
                depth += text.reduce(0) { $0 + ($1 == "{" ? 1 : ($1 == "}" ? -1 : 0)) }
                if depth <= 0 {
                    return number
                }
            }
            return lines.count
        }

        /// Whether no offset on `reference`'s line can lie in the block
        /// opened on `head`, a line of another file: the reference's line
        /// ends before the head line starts, or starts after the closing
        /// line and its line break.
        func surelyOutside(_ reference: SyntaxModuleRendering.Line, block head: SyntaxModuleRendering.Line) -> Bool {
            let spelled = span(of: reference)
            let opening = span(of: head)
            let last = SyntaxModuleRendering.Line(target: head.target, file: head.file, line: closing(of: head))
            let closed = span(of: last)
            return spelled.upperBound <= opening.lowerBound || spelled.lowerBound > closed.upperBound
        }
    }
}
