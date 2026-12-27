//
//  CrossCheckRenameMap+Items.swift
//  SwiftStatsCoreTests
//
//  A cross-check item under new names, as a line of text with every field.
//  Lists that the block sorts by name (a cycle's members, the cycles it
//  overlaps, the pairs that explain a value) are sorted here again, since new
//  names sort otherwise. Two spellings of one name are two lines: a scalar
//  past ASCII is written as its code.
//

@testable import SwiftStatsCore

extension CrossCheckRenameMap {
    /// `item` under the new names, with every field.
    func line(_ item: CrossCheckItem) -> String {
        let fields = [item.family.rawValue, item.kind.rawValue, item.side?.rawValue ?? "both"] + fields(item.detail)
        return PBTTrace.ascii(fields.joined(separator: " | "))
    }

    /// The fields of `detail`.
    private func fields(_ detail: CrossCheckItem.Detail) -> [String] {
        switch detail {
        case .indexPair(let pair):
            [
                words(pair.fromModule), words(pair.toModule), pair.edgeKind, "\(pair.references ?? -1)",
                "\(pair.files)"
            ]

        case .syntaxPair(let pair):
            [
                words(pair.fromModule), words(pair.toModule), "\(pair.facts)", "\(pair.conditionalFacts)",
                "\(pair.exportedFacts)", "\(pair.conditions)", "\(pair.files)"
            ]

        case .moduleValue(let value):
            [words(value.module), value.value, "\(value.syntax ?? -1)", "\(value.index ?? -1)"]
                + value.explainedBy.map { "\(words($0.fromModule)) > \(words($0.toModule)) \($0.side)" }.sorted()

        case .indexEdge(let edge):
            [endpoint(edge.source), endpoint(edge.target), "\(edge.rows)", "\(edge.mask)"]
                + [place(edge.file, edge.line, edge.column)]

        case .syntaxEdge(let edge):
            [
                endpoint(edge.source), endpoint(edge.target), "\(edge.kinds)", edge.targetClass ?? "",
                "\(edge.aliasOnly)", "\(edge.references)", place(edge.file, edge.line, nil)
            ]

        case .indexReferrer(let referrer):
            [
                endpoint(referrer.target), referrer.source.map(endpoint) ?? "",
                referrer.fromContainer.map(key) ?? "", "\(referrer.mask)",
                place(referrer.file, referrer.line, referrer.column)
            ]

        case .syntaxReferrer(let referrer):
            [endpoint(referrer.target), endpoint(referrer.source)]

        case let .cycle(cycle, _):
            [members(cycle.members)] + cycle.overlapping.map(members).sorted()

        case .testModule(let module):
            [words(module.module), "\(module.syntaxEdges)"]
        }
    }

    /// A cycle's members.
    private func members(_ members: [CrossCheckEndpoint]) -> String {
        members.map(endpoint).sorted().joined(separator: ", ")
    }

    /// An endpoint, with every field.
    private func endpoint(_ endpoint: CrossCheckEndpoint) -> String {
        [
            words(endpoint.module), words(endpoint.typePath), endpoint.typeFile, endpoint.kindClass.rawValue,
            endpoint.localTo.map(key) ?? "", "\(endpoint.sharedBy ?? 1)"
        ]
        .joined(separator: "/")
    }

    /// A position; `-1` for a missing number.
    private func place(_ file: String?, _ line: Int?, _ column: Int?) -> String {
        "\(file ?? ""):\(line ?? -1):\(column ?? -1)"
    }
}
