//
//  MutantKeyGen+Order.swift
//  SwiftStatsCoreTests
//
//  Three mutant keys for P3.2, `MutantKey`'s ordering law. Keys compare by
//  path, line, column, operator and occurrence, so the first part that
//  differs decides; independent keys almost always differ in their path,
//  which leaves the later parts unchecked. So the first key is drawn from
//  P3.1's parts, its path sometimes an accented one, and each later key is
//  the one before it with one step: the same key, the same with its path
//  respelled (decomposed or composed, a different string of scalars that
//  `==` and `<` read as the same), or one part taken from another drawn
//  key. A pair of neighbours then differs in at most one part and the
//  outer pair in at most two, so each part's place in the order, and two
//  parts' places against each other, are reached. Each path and operator
//  ends in a NUL it holds nowhere else, so none begins another: Swift's
//  `String <` (macOS 27.2.1) isn't a strict weak order when one string
//  begins another spelled otherwise (pinned by `MutantKeyExampleTests`'
//  `respelledPrefixUnordered`). The engine has no `flatMap`, so the two
//  other keys and both steps are drawn up front.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

extension MutantKeyGen {
    /// How a triple's next key differs from the one before it.
    enum Step: CaseIterable, Sendable {
        /// The same key.
        case same
        /// The same key, its path respelled in the other normal form.
        case respelled
        /// The path of another key.
        case path
        /// The line of another key.
        case line
        /// The column of another key.
        case column
        /// The operator of another key.
        case operatorID
        /// The occurrence of another key.
        case occurrence
    }

    /// P3.2's input: three keys, each the one before it with one step.
    struct Triple: Sendable, CustomTestStringConvertible {
        /// The keys, in the order drawn.
        let keys: [MutantKey]

        /// Each key's spelling and five parts, in ASCII (`PBTTrace.ascii`).
        var testDescription: String {
            PBTTrace.ascii(keys.map { "\($0.description.debugDescription) (" + MutantKeyGen.parts(of: $0) + ")" }
                .joined(separator: "; "))
        }
    }

    /// Paths holding a scalar that composes with a combining mark, written
    /// composed and decomposed, so a respelled path differs in scalars.
    static let accentedPaths = [
        "Sources/Caf\u{E9}.swift",
        "Sources/Cafe\u{301}.swift",
        "Sources/\u{C5}ngstr\u{F6}m.swift",
        "Sources/A\u{30A}ngstro\u{308}m.swift"
    ]
    /// Weight of P3.1's paths in a triple's first key.
    static let domainPathWeight = 3.0
    /// A path for a triple: one of P3.1's, or an accented one.
    static let orderPath = Gen.frequency(
        (domainPathWeight, path),
        (classWeight, Pick.element(of: accentedPaths))
    )
    /// What ends each path and operator a triple draws: the smallest
    /// scalar, so the order of two texts neither of which begins the
    /// other is kept.
    static let terminator: Unicode.Scalar = "\u{0}"
    /// A key whose path may be accented, its path and operator each ended
    /// by `terminator` (`prefixFree(_:)`).
    static let orderKey = zip(orderPath, operatorID, number, number, occurrence)
        .map { path, operatorID, line, column, occurrence in
            MutantKey(
                path: prefixFree(path, fallback: fallbackPath),
                operatorID: prefixFree(operatorID, fallback: fallbackOperator),
                line: line,
                column: column,
                occurrence: occurrence
            )
        }
    /// A step, each equally likely.
    static let step = Pick.element(of: Step.allCases)

    /// Three keys: a first one, the second a step from it, and the third a
    /// step from the second, each step's part taken from its own drawn key.
    static let triple = zip(orderKey, orderKey, orderKey, step, step)
        .map { first, other, another, toSecond, toThird in
            let second = stepped(first, by: toSecond, from: other)
            return Triple(keys: [first, second, stepped(second, by: toThird, from: another)])
        }

    /// `text` without its NULs, `fallback` when that leaves it empty, then
    /// ended by one NUL. Assumed bound: no path or operator a triple draws
    /// begins another, read as scalars or canonically, so none falls in
    /// the quirk of `String <` that `respelledPrefixUnordered` pins, where
    /// `"cafe\u{301}"` and `"caf\u{E9}s"` come neither before the other
    /// nor equal, though `"caf\u{E9}" == "cafe\u{301}"` comes before the
    /// second. Respelling keeps the NUL last, so two spellings of one path
    /// still differ in scalars; real paths and operators hold no NUL.
    static func prefixFree(_ text: String, fallback: String) -> String {
        var scalars = String.UnicodeScalarView(text.unicodeScalars.filter { $0 != terminator })
        if scalars.isEmpty {
            scalars = fallback.unicodeScalars
        }
        scalars.append(terminator)
        return String(scalars)
    }

    /// `key` after `step`, the part it changes taken from `source`.
    static func stepped(_ key: MutantKey, by step: Step, from source: MutantKey) -> MutantKey {
        MutantKey(
            path: step == .path ? source.path : step == .respelled ? respelled(key.path) : key.path,
            operatorID: step == .operatorID ? source.operatorID : key.operatorID,
            line: step == .line ? source.line : key.line,
            column: step == .column ? source.column : key.column,
            occurrence: step == .occurrence ? source.occurrence : key.occurrence
        )
    }

    /// `path` decomposed, or composed when decomposing changes no scalar;
    /// `path` itself when neither does.
    static func respelled(_ path: String) -> String {
        let decomposed = path.decomposedStringWithCanonicalMapping
        guard decomposed.unicodeScalars.elementsEqual(path.unicodeScalars) else {
            return decomposed
        }
        return path.precomposedStringWithCanonicalMapping
    }
}

extension MutantKeyGen {
    /// What P3.2 counts when two of a triple's keys are equal.
    static let equalPair = "a pair equal"
    /// What it counts when two equal keys' paths differ in scalars.
    static let respelledPair = "a pair equal, its paths differing in scalars"
    /// What it counts when all three keys differ, so they form a chain.
    static let threeDifferent = "three different keys"
    /// What it counts when two keys differ in exactly two parts.
    static let twoParts = "a pair differing in two parts"
    /// The parts in which the outer pair of a triple may differ: two steps.
    static let stepsPerTriple = 2

    /// What P3.2 counts when two keys differ only in `part`.
    static func onlyIn(_ part: Step) -> String {
        "a pair differing only in the \(part)"
    }

    /// The parts `lhs` and `rhs` differ in, as `==` reads each: path,
    /// line, column, operator and occurrence, in that order.
    static func differingParts(_ lhs: MutantKey, _ rhs: MutantKey) -> [Step] {
        [
            (lhs.path != rhs.path, Step.path),
            (lhs.line != rhs.line, .line),
            (lhs.column != rhs.column, .column),
            (lhs.operatorID != rhs.operatorID, .operatorID),
            (lhs.occurrence != rhs.occurrence, .occurrence)
        ]
        .filter(\.0)
        .map(\.1)
    }

    /// The classes P3.2's antecedents fall in for `keys`: each pair's
    /// differing parts, equal pairs (with paths differing in scalars), and
    /// three different keys.
    static func orderLabels(of keys: [MutantKey]) -> [String] {
        var labels: Set<String> = []
        for first in keys.indices {
            for second in keys.indices where first < second {
                let parts = differingParts(keys[first], keys[second])
                let samePath = keys[first].path.unicodeScalars.elementsEqual(keys[second].path.unicodeScalars)
                switch parts.count {
                case 0:
                    labels.insert(equalPair)
                    if samePath == false {
                        labels.insert(respelledPair)
                    }
                case 1:
                    labels.insert(onlyIn(parts[0]))
                case stepsPerTriple:
                    labels.insert(twoParts)
                default:
                    break
                }
            }
        }
        if Set(keys).count == keys.count {
            labels.insert(threeDifferent)
        }
        return labels.sorted()
    }
}
