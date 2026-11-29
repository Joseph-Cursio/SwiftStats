//
//  TargetOrderGen.swift
//  SwiftStatsCoreTests
//
//  A target of the fixture corpus collected in a drawn order, for P4.10
//  (design §4.2): a target, drawn by its index; whether one of its files
//  is copied under a new name, which makes every key that file declares
//  outside a file scope collide, so the collision resolver has work in
//  any target; which file; and a key for each file, whose order is the
//  order the files are collected in. The keys shrink toward all zero,
//  which is path order, and the copy toward none.
//

import PropertyBased

/// Generators of a corpus target collected in a drawn order.
enum TargetOrderGen {
    /// The keys drawn (forced: one per file of the largest fixture target,
    /// `Index/Sources/IndexCore`'s 15, and its copy; a fixed count keeps
    /// shrinking short, design D7).
    static let keyCount = 16
    /// The largest key drawn: one below the key count, so sixteen files can
    /// take any order (ties go by index) and a failure shrinks in few
    /// steps (with keys up to 65,535 a planted failure took up to 35 s to
    /// shrink, measured at step 19).
    static let largestKey = keyCount - 1
    /// The largest file index drawn for the copy, taken modulo the
    /// target's file count (assumed: past any fixture target's count).
    static let largestPick = 65_535

    /// What the meta-test and P4.10's tally count when the target has
    /// several files, its copy included.
    static let severalFiles = "a target of several files"
    /// What they count when a file is copied.
    static let copied = "a file copied"
    /// What they count when the drawn order isn't path order.
    static let reordered = "files collected out of path order"

    /// A target of `targets`, which must not be empty, maybe with a copy,
    /// and the order to collect its files in.
    static func cases(in targets: [CorpusTarget]) -> Generator<TargetCase, AnySequence<Any>> {
        zip(
            Gen<Int>.value(in: targets.indices),
            Gen<Int>.value(in: 0...1),
            Gen<Int>.value(in: 0...largestPick),
            Gen<Int>.value(in: 0...largestKey).array(of: keyCount...keyCount)
        )
        .map { index, copies, copy, keys in
            TargetCase(target: targets[index], targetIndex: index, copies: copies == 1, copy: copy, keys: keys)
        }
        .eraseToAny()
    }

    /// The classes `target` falls in, for the meta-test and P4.10's tally:
    /// whether it has several files, whether a file is copied, and whether
    /// its order isn't path order.
    static func labels(of target: TargetCase) -> [String] {
        let classes = [
            (target.files.count > 1, severalFiles),
            (target.copied != nil, copied),
            (target.order != Array(target.files.indices), reordered)
        ]
        return classes.filter(\.0).map(\.1).sorted()
    }
}
