//
//  SyntaxTypeJoin+Contexts.swift
//  SwiftStatsCore
//
//  Where the types local to no function lie (M7b, design §3.4): in a stored
//  property's initial value, an enum case's default value or a
//  declaration's attributes. SwiftCodeMetrics keeps no record of such code
//  unless it branches, only a key: `<context> `, then SwiftStats' key of the
//  same context (`KeyContext`). The two can differ in spacing (issue 116)
//  and in whether they name the file, so they are compared without either.
//  Files are walked for their contexts only when a type asks for one.
//

import SwiftCodeMetrics
import SwiftSyntax

extension SyntaxTypeJoin {
    /// Where a local type lies: a file and its tree bytes.
    struct Area: Hashable, Sendable {
        /// The file.
        let file: String
        /// The tree bytes.
        let range: Range<Int>
    }

    /// The contexts of the files local types are in.
    struct LocalContexts {
        /// What starts SwiftCodeMetrics' key of a context.
        private static let mark = "<context> "

        /// The trees.
        private let offsets: TreeOffsets
        /// The contexts found so far, by file.
        private var byFile: [String: [KeyContext]] = [:]

        /// The contexts in the trees of `offsets`.
        init(offsets: TreeOffsets) {
            self.offsets = offsets
        }

        /// `key`, a context's in `file`, without the file and spacing.
        private static func compared(_ key: String, in file: String) -> String {
            key.replacing(" @ \(file)", with: "").filter { $0.isWhitespace == false }
        }

        /// Where the context with SwiftCodeMetrics' key `localTo` lies in
        /// `files`; several places when two default values of one enum case
        /// share the key, and none when no context has it.
        mutating func areas(of localTo: MemberKey, in files: Set<String>) -> [Area] {
            guard localTo.text.hasPrefix(Self.mark) else {
                return []
            }
            let key = String(localTo.text.dropFirst(Self.mark.count))
            return files.sorted(by: NFC.precedes).flatMap { file in
                let sought = Self.compared(key, in: file)
                return contexts(in: file, module: localTo.module)
                    .filter { Self.compared($0.key, in: file) == sought }
                    .map { Area(file: file, range: $0.range) }
            }
        }

        /// The contexts of `file`, of module `module`; none for a file not
        /// parsed.
        private mutating func contexts(in file: String, module: String) -> [KeyContext] {
            if let known = byFile[file] {
                return known
            }
            guard let tree = offsets.trees[file] else {
                return []
            }
            let context = FileContext(
                module: module,
                file: file,
                isTestTarget: false,
                testCaseClasses: [],
                converter: SourceLocationConverter(fileName: file, tree: tree),
                firstLineColumnOffset: 0
            )
            let found = FunctionCollector.walked(tree, context: context).contexts
            byFile[file] = found
            return found
        }
    }
}
