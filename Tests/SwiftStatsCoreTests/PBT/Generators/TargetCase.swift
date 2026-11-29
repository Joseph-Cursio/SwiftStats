//
//  TargetCase.swift
//  SwiftStatsCoreTests
//
//  P4.10's input: a target of the corpus, maybe one of its files copied
//  under a new name in the same folder (so every key it declares that
//  isn't file-scoped collides), and the order its files are collected in;
//  built once, when drawn. A failure report names the target, the copy
//  and the order.
//

import Testing

/// A target's files, maybe with a copy, and the order to collect them in.
struct TargetCase: Sendable, CustomTestStringConvertible {
    /// The target's index among the corpus's targets.
    let targetIndex: Int
    /// The target's name.
    let name: String
    /// Whether the target is a test target.
    let isTestTarget: Bool
    /// The target's files in path order, the copy last when there is one.
    let files: [CorpusSource]
    /// The index in `files` of the file copied, when one is.
    let copied: Int?
    /// The indices of `files` in the order they are collected in.
    let order: [Int]

    /// The target, the copy and the order, by path.
    var testDescription: String {
        let copy = copied.map { " with \(files[$0].path) copied as \(files[files.count - 1].path)" } ?? ""
        return "\(name)\(copy), collected in the order \(order.map { files[$0].path })"
    }

    /// The case of `target`, at `targetIndex` among the corpus's targets,
    /// with its file `copy` (taken modulo the count) copied when `copies`
    /// is set, collected in the order of `keys`: file `index` at the place
    /// of `keys[index]` among the first `files.count` keys, ties by index.
    init(target: CorpusTarget, targetIndex: Int, copies: Bool, copy: Int, keys: [Int]) {
        let index = copy % target.files.count
        var listed = target.files
        if copies {
            let original = target.files[index]
            let path = original.path.hasSuffix(".swift")
                ? String(original.path.dropLast(".swift".count)) + "+Copy.swift"
                : original.path + "+Copy"
            // The bytes decoded once already, so they decode again.
            listed.append(CorpusSource(path: path, bytes: original.bytes) ?? original)
        }
        self.targetIndex = targetIndex
        name = target.name
        isTestTarget = target.isTestTarget
        files = listed
        copied = copies ? index : nil
        order = listed.indices.sorted { first, second in
            let firstKey = keys[first % keys.count]
            let secondKey = keys[second % keys.count]
            return firstKey == secondKey ? first < second : firstKey < secondKey
        }
    }
}
