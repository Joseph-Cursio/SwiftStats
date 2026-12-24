//
//  TreeOffsets+Conditional.swift
//  SwiftStatsCore
//
//  Which tree offsets are inside an `#if` (issue 147). SwiftCodeMetrics
//  reads every clause of an `#if` and the index only the active one, so a
//  reference written in a clause may be on the syntax side alone. The
//  condition isn't evaluated: any clause counts, `#else` too.
//

import SwiftSyntax

extension TreeOffsets {
    /// Collects the outermost `#if` blocks of a file, whatever they hold:
    /// statements, members, attributes or a chain of calls.
    private final class Collector: SyntaxVisitor {
        /// The blocks' ranges, in source order.
        private(set) var ranges: [Range<Int>] = []

        /// A collector that reads the source as written.
        init() {
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
            let start = node.positionAfterSkippingLeadingTrivia.utf8Offset
            ranges.append(start ..< node.endPositionBeforeTrailingTrivia.utf8Offset)
            return .skipChildren
        }

        deinit {
            // Nothing to release beyond stored properties.
        }
    }

    /// The outermost `#if` blocks of each of `files` that has one, by path.
    static func conditionalBlocks(of files: [ParsedFile]) -> [String: [Range<Int>]] {
        var blocks: [String: [Range<Int>]] = [:]
        for file in files where file.source.contains("#if") {
            let collector = Collector()
            collector.walk(file.tree)
            if collector.ranges.isEmpty == false {
                blocks[file.path] = collector.ranges
            }
        }
        return blocks
    }

    /// Whether a reference to the type name `spelling` at tree offset
    /// `offset` is inside an `#if`, when it is in one of `files`: in each of
    /// them that spells the name there, or in each of them when none does.
    func isConditional(_ spelling: String, at offset: Int, in files: [String]) -> Bool {
        let spelled = files.count > 1 ? files.filter { lastName(of: spelling, at: offset, in: $0) != nil } : files
        let candidates = spelled.isEmpty ? files : spelled
        return candidates.isEmpty == false && candidates.allSatisfy { file in
            (conditionalBlocks[file] ?? []).contains { $0.contains(offset) }
        }
    }
}
