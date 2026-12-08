//
//  MutantKeyGen+Order.swift
//  SwiftStatsCoreTests
//
//  Three mutant keys for P3.2, `MutantKey`'s ordering law. Keys compare by
//  path, line, column, operator and occurrence, so the first part that
//  differs decides; independent keys almost always differ in their path,
//  which leaves the later parts unchecked. So the first key is drawn from
//  P3.1's parts, its path and operator sometimes accented ones, and each
//  later key is the one before it with one step: the same key, the same
//  with its path respelled (decomposed or composed, a different string of
//  scalars that `==` and `<` read as the same), the same with its path or
//  its operator respelled and lengthened by one letter, or one part taken
//  from another drawn key. A pair of neighbours then differs in at most
//  one part and the outer pair in at most two, so each part's place in
//  the order, and two parts' places against each other, are reached.
//  Paths and operators may begin one another, respelled too: a lengthened
//  respelling makes a text written decomposed begin one written composed,
//  or the other way round, and some accented paths and operators end
//  right after the accented letter. There Swift's `String <`
//  (macOS 27.2.1) isn't a strict weak order, so keys compare paths and
//  operators in NFC, by their bytes (decided 2026-12-04,
//  `MutantKeyExampleTests`' `respelledPrefixOrdered`). The engine has no
//  `flatMap`, so the two other keys and both steps are drawn up front.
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
        /// The same key, its path respelled and followed by
        /// `extensionSuffix`, so the path before, spelled otherwise when
        /// accented, begins it.
        case extended
        /// The same key, its operator respelled and followed by
        /// `extensionSuffix`, so the operator before, spelled otherwise
        /// when accented, begins it.
        case extendedOperator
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
    /// composed and decomposed, so a respelled path differs in scalars;
    /// and three short paths ending right after an accented letter, two
    /// of them decomposed, so `Step.extended` makes one begin another
    /// spelled otherwise.
    static let accentedPaths = [
        "Sources/Caf\u{E9}.swift",
        "Sources/Cafe\u{301}.swift",
        "Sources/\u{C5}ngstr\u{F6}m.swift",
        "Sources/A\u{30A}ngstro\u{308}m.swift",
        "Sources/Cafe\u{301}",
        "Sources/Nai\u{308}",
        "Sources/Caf\u{E9}"
    ]
    /// Operators holding a scalar that composes with a combining mark,
    /// each ending right after it, written composed and decomposed, so
    /// `Step.extendedOperator` makes one begin another spelled otherwise.
    static let accentedOperators = ["Swap\u{E9}", "Swape\u{301}", "Nai\u{308}"]
    /// Weight of P3.1's paths in a triple's first key.
    static let domainPathWeight = 3.0
    /// Weight of P3.1's operators in a triple's first key.
    static let domainOperatorWeight = 3.0
    /// A path for a triple: one of P3.1's, or an accented one.
    static let orderPath = Gen.frequency(
        (domainPathWeight, path),
        (classWeight, Pick.element(of: accentedPaths))
    )
    /// An operator for a triple: one of P3.1's, or an accented one.
    static let orderOperator = Gen.frequency(
        (domainOperatorWeight, operatorID),
        (classWeight, Pick.element(of: accentedOperators))
    )
    /// A key whose path and operator may be accented.
    static let orderKey = zip(orderPath, orderOperator, number, number, occurrence)
        .map { path, operatorID, line, column, occurrence in
            MutantKey(path: path, operatorID: operatorID, line: line, column: column, occurrence: occurrence)
        }
    /// What `Step.extended` and `Step.extendedOperator` append: one ASCII
    /// letter. A text holding one decomposed letter is then as many UTF-8
    /// bytes as its lengthened composed respelling, and there `String <` orders neither before
    /// the other (measured on Swift 6.4.2: a suffix of another length, or
    /// another key's path, almost never shows it).
    static let extensionSuffix = "s"
    /// A step, each equally likely.
    static let step = Pick.element(of: Step.allCases)

    /// Three keys: a first one, the second a step from it, and the third a
    /// step from the second, each step's part taken from its own drawn key.
    static let triple = zip(orderKey, orderKey, orderKey, step, step)
        .map { first, other, another, toSecond, toThird in
            let second = stepped(first, by: toSecond, from: other)
            return Triple(keys: [first, second, stepped(second, by: toThird, from: another)])
        }

    /// `key` after `step`, the part it changes taken from `source`.
    static func stepped(_ key: MutantKey, by step: Step, from source: MutantKey) -> MutantKey {
        MutantKey(
            path: steppedPath(key.path, by: step, from: source.path),
            operatorID: steppedOperator(key.operatorID, by: step, from: source.operatorID),
            line: step == .line ? source.line : key.line,
            column: step == .column ? source.column : key.column,
            occurrence: step == .occurrence ? source.occurrence : key.occurrence
        )
    }

    /// `path` after `step`, another key's path being `source`.
    static func steppedPath(_ path: String, by step: Step, from source: String) -> String {
        switch step {
        case .path:
            source

        case .respelled:
            respelled(path)

        case .extended:
            respelled(path) + extensionSuffix

        case .same, .extendedOperator, .line, .column, .operatorID, .occurrence:
            path
        }
    }

    /// `operatorID` after `step`, another key's operator being `source`.
    static func steppedOperator(_ operatorID: String, by step: Step, from source: String) -> String {
        switch step {
        case .operatorID:
            source

        case .extendedOperator:
            respelled(operatorID) + extensionSuffix

        case .same, .respelled, .extended, .path, .line, .column, .occurrence:
            operatorID
        }
    }

    /// `text` decomposed, or composed when decomposing changes no scalar;
    /// `text` itself when neither does.
    static func respelled(_ text: String) -> String {
        let decomposed = text.decomposedStringWithCanonicalMapping
        guard decomposed.unicodeScalars.elementsEqual(text.unicodeScalars) else {
            return decomposed
        }
        return text.precomposedStringWithCanonicalMapping
    }
}

extension MutantKeyGen {
    /// What P3.2 counts when two of a triple's keys are equal.
    static let equalPair = "a pair equal"
    /// What it counts when two equal keys' paths differ in scalars.
    static let respelledPair = "a pair equal, its paths differing in scalars"
    /// What it counts when one of two different paths begins the other in
    /// NFC but not as written, where `String <` isn't a strict weak order.
    static let respelledPrefix = "a pair whose paths differ, one beginning the other respelled"
    /// What it counts when two keys differ only in their operators, one
    /// beginning the other in NFC but not as written.
    static let respelledOperatorPrefix = "a pair differing only in the operator, one beginning the other respelled"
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

    /// Whether `lhs` and `rhs` differ and one begins the other in NFC, by
    /// bytes, though neither begins the other as written.
    static func beginsRespelled(_ lhs: String, _ rhs: String) -> Bool {
        let left = Array(lhs.precomposedStringWithCanonicalMapping.utf8)
        let right = Array(rhs.precomposedStringWithCanonicalMapping.utf8)
        let written = lhs.unicodeScalars.starts(with: rhs.unicodeScalars)
            || rhs.unicodeScalars.starts(with: lhs.unicodeScalars)
        return lhs != rhs && (left.starts(with: right) || right.starts(with: left)) && written == false
    }

    /// The classes P3.2's antecedents fall in for `keys`: each pair's
    /// differing parts, equal pairs (with paths differing in scalars),
    /// pairs whose paths differ, one respelled beginning the other, pairs
    /// differing only in operators, one respelled beginning the other, and
    /// three different keys.
    static func orderLabels(of keys: [MutantKey]) -> [String] {
        var labels: Set<String> = []
        for first in keys.indices {
            for second in keys.indices where first < second {
                let parts = differingParts(keys[first], keys[second])
                let samePath = keys[first].path.unicodeScalars.elementsEqual(keys[second].path.unicodeScalars)
                if beginsRespelled(keys[first].path, keys[second].path) {
                    labels.insert(respelledPrefix)
                }
                if parts == [.operatorID], beginsRespelled(keys[first].operatorID, keys[second].operatorID) {
                    labels.insert(respelledOperatorPrefix)
                }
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
