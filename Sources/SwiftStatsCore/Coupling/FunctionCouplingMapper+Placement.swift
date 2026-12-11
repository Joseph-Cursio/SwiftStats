//
//  FunctionCouplingMapper+Placement.swift
//  SwiftStatsCore
//
//  Subscript placement (M7b, design §2.2), and the order of the mapper's
//  warnings. A subscript with explicit accessors has no SwiftCodeMetrics
//  record: SwiftCodeMetrics puts its parameters on its first accessor with
//  a body, and an accessor's parent key names its nearest SwiftCodeMetrics
//  record, never the subscript. So the placement starts from SwiftStats'
//  records: a subscript no SwiftCodeMetrics record joined takes the
//  parameter kinds of the first of its accessor records (those whose
//  parent key is its key), by start line and column, whose joined
//  SwiftCodeMetrics record has parameters. Its status is
//  `throughAccessors`; its fan-out and shared state stay null, because the
//  accessors hold them. A subscript none of whose accessors carries
//  parameters gets no values.
//

import SwiftCodeMetrics

extension FunctionCouplingMapper {
    /// A warning the mapping gives, with the line of the record it names.
    struct Problem: Hashable, Sendable {
        /// The record's file.
        let file: String
        /// The record's start line.
        let line: Int
        /// The warning's text.
        let message: String

        /// Whether `lhs` is listed before `rhs`: by file, line and message,
        /// texts by `NFC.precedes`, code point order breaking a tie.
        static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
            if textPrecedes(lhs.file, rhs.file) {
                return true
            }
            if textPrecedes(rhs.file, lhs.file) {
                return false
            }
            if lhs.line != rhs.line {
                return lhs.line < rhs.line
            }
            return textPrecedes(lhs.message, rhs.message)
        }
    }

    /// Whether `lhs` comes before `rhs` by `NFC.precedes`, code point order
    /// breaking a tie between canonically equal texts.
    static func textPrecedes(_ lhs: String, _ rhs: String) -> Bool {
        NFC.precedes(lhs, rhs) || !NFC.precedes(rhs, lhs) && CodePointOrder.precedes(lhs, rhs)
    }

    /// The values placed on `joined`'s subscripts that no SwiftCodeMetrics
    /// record joined, by their places in `joined.records`: the parameter
    /// kinds of each one's first accessor, in source order, whose joined
    /// record in `syntax` carries them.
    static func placements(in joined: SyntaxRecordJoin.Joined, syntax: PackageSyntax) -> [Int: FunctionCoupling] {
        let records = joined.records
        var accessors: [String: [Int]] = [:]
        for index in records.indices where records[index].kind == .accessor {
            if let parent = records[index].parentKey {
                accessors[parent, default: []].append(index)
            }
        }
        var placed: [Int: FunctionCoupling] = [:]
        let unjoined = records.indices.filter { joined.matches[$0] == nil }
        for index in unjoined where records[index].kind == .subscriptDeclaration {
            let ordered = (accessors[records[index].key] ?? []).sorted { lhs, rhs in
                let left = records[lhs].range.start
                let right = records[rhs].range.start
                return (left.line, left.column) < (right.line, right.column)
            }
            for accessor in ordered {
                guard let match = joined.matches[accessor], syntax.modules[match.module].hasCoupling else {
                    continue
                }
                if let counts = syntax.modules[match.module].analysis.functions[match.record].parameters {
                    placed[index] = FunctionCoupling(
                        status: .placed,
                        fanOut: nil,
                        parameters: parameters(counts),
                        common: nil
                    )
                    break
                }
            }
        }
        return placed
    }
}
