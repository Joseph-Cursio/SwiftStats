//
//  ResultsFileGenTests+Occurrences.swift
//  SwiftStatsCoreTests
//
//  The classes the results-file meta-test sorts P3.6's refusals by an
//  occurrence below 0 into: the kind of line that refused, the
//  occurrence named, and whether the line held two different ones.
//

@testable import SwiftStatsCore

/// The classes of P3.6's refusals by an occurrence below 0.
extension ResultsFileGenTests {
    /// The classes of a file refused by an occurrence below 0 at line
    /// `index` of `draft`, naming `occurrence`: the kind of line, which
    /// occurrence, and whether the line holds two different ones.
    static func negativeLabels(of draft: ResultsFileDraft, refusingAt index: Int, occurrence: Int) -> [String] {
        let kind: String
        let indices: [Int]
        switch draft.lines[index].draft {
        case let .mutant(mutant):
            (kind, indices) = ("a mutant line", [mutant.key])
        case let .retired(_, keys, _):
            (kind, indices) = ("a retired line", keys)
        case let .header(header):
            if case .delta = header.tree {
                (kind, indices) = ("a delta header's not-covered list", header.notCovered)
            } else {
                (kind, indices) = ("another header's not-covered list", header.notCovered)
            }
        default:
            (kind, indices) = ("another line", [])
        }
        let negatives = Set(indices.map { ResultsLineObjects.key(at: $0, in: draft.keys).occurrence }.filter { $0 < 0 })
        let named = occurrence == Int.min ? "refused naming Int.min" : "refused naming \(occurrence)"
        let classes = ["refused by " + kind, named]
        return negatives.count > 1 ? classes + ["refused by a line holding two occurrences below 0"] : classes
    }
}
