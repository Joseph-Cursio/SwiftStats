//
//  SyntaxAnalysisCase.swift
//  SwiftStatsCoreTests
//
//  One draw of `SyntaxAnalysisGen`: the edits as `BuilderJoinModel` reads
//  them, and what each of the draw's own decisions put there, by which
//  `SyntaxAnalysisGen+Labels` counts it.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// Edits of the fixed package, and which decisions made them.
struct SyntaxAnalysisCase: Sendable, CustomTestStringConvertible {
    /// What single decisions of the draw put in it.
    struct Marks: Sendable {
        /// The members of the cycle drawn with records left out.
        var cycle: [BuilderJoinModel.ModuleType] = []
        /// The reference in the record of the second `Book`.
        var inSecond: BuilderJoinModel.Reference?
        /// The reference to the second `Book`.
        var toSecond: BuilderJoinModel.Reference?
        /// The edge left with no reference.
        var bare: BuilderJoinModel.DrawnEdge?
        /// The reference two files hold, in an `#if` of one.
        var halfConditional: BuilderJoinModel.Reference?
        /// The reference held by the other file alone.
        var elsewhere: BuilderJoinModel.Reference?
        /// The second entry of an edge.
        var second: BuilderJoinModel.DrawnEdge?
        /// The reference of another bucket.
        var offBucket: BuilderJoinModel.Reference?
    }

    /// The edits.
    let draw: BuilderJoinModel.Draw
    /// What single decisions put there.
    let marks: Marks

    /// The model of the package after the edits.
    var model: BuilderJoinModel {
        BuilderJoinModel(base: SyntaxAnalysisGen.base, draw: draw)
    }

    /// The edits, a clause for each.
    var testDescription: String {
        let base = SyntaxAnalysisGen.base
        let omitted = draw.omitted.sorted().map { place in
            let record = base.records[place]
            return "without \(record.isExtension ? "extension " : "")\(record.type) at \(record.file):\(record.line)"
        }
        let split = draw.splitFiles.isEmpty ? [] : ["Book split: " + draw.splitFiles.joined(separator: ", ")]
        let edges = draw.edges.map { edge in
            "\(Self.name(edge.source)) > \(Self.name(edge.target)) \(edge.kinds.map(\.rawValue))"
                + " \(edge.targetClass?.rawValue ?? "no class")\(edge.isWeakOrUnowned ? " weak" : "")"
        }
        let references = draw.references.map { reference in
            let slot = base.slots[reference.slot]
            return "\(reference.spelling) at \(slot.file):\(slot.line)"
                + " in \(reference.holder.map { "the declarations of \(Self.name($0))" } ?? "a function")"
                + " to \(reference.target.map(Self.name) ?? "nothing") (\(reference.bucket?.rawValue ?? "no bucket"))"
        }
        return (omitted + split + edges + references).joined(separator: "; ")
    }

    /// `type`'s path, with its file when it is keyed by one.
    private static func name(_ type: BuilderJoinModel.ModuleType) -> String {
        type.path + (type.file.map { " @ \($0)" } ?? "")
    }
}
