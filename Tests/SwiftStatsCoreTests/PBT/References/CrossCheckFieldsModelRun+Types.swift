//
//  CrossCheckFieldsModelRun+Types.swift
//  SwiftStatsCoreTests
//
//  The fields model's edges and referrers: the M7b design's §6.2.3 and
//  §6.2.4, with the fields §6.6 gives them. Stored edges and rows whose
//  endpoints share their keys are one edge or one referrer, and merge as
//  §6.2's opening paragraph says: masks OR-ed, kinds united, references
//  summed, `aliasOnly` AND-ed, the class of the first edge in identity
//  order, and the first place of those that have one, which can be
//  another's. A container's description that its rows spell in two ways is
//  written as erratum E14 says.
//

/// Edges and referrers.
extension CrossCheckFieldsModelRun {
    /// Who refers to a type.
    private enum Referrer: Hashable {
        /// What isn't owned by a type, by its description in any spelling.
        case container(String)
        /// A type, by its key.
        case type(CrossCheckReference.Key)
    }

    /// A type and what refers to it.
    private struct Pair: Hashable {
        /// The referring type or container.
        let source: Referrer
        /// The referenced type.
        let target: CrossCheckReference.Key
    }

    /// A syntax edge's pair of keys.
    private static func pair(_ edge: CrossCheckReference.SyntaxEdge) -> Pair {
        Pair(source: .type(edge.source.key), target: edge.target.key)
    }

    /// The parts of `edge`'s two ends, its source's first, each by §3.6's
    /// identity: the texts identity order compares.
    private static func ends(_ edge: CrossCheckReference.SyntaxEdge) -> [String] {
        [edge.source, edge.target].flatMap { $0.key.parts + [$0.localTo] }
    }

    /// The fields `merged` syntax edges give together: the kinds united and
    /// sorted, the references summed, `aliasOnly` when every one is, the
    /// first place, and the target class of the first edge in identity
    /// order, code points deciding.
    private static func evidence(
        _ merged: [CrossCheckReference.SyntaxEdge]
    ) -> [String: CrossCheckFieldsModel.Value] {
        let place = merged.compactMap(place).min(by: CrossCheckFieldsModel.Place.precedes)
        let first = merged.min { lhs, rhs in
            ends(lhs).lexicographicallyPrecedes(ends(rhs), by: CrossCheckFieldsModel.scalarsPrecede)
        }
        return [
            "kinds": .texts(Set(merged.flatMap(\.kinds)).sorted(by: CrossCheckFieldsModel.scalarsPrecede)),
            "targetClass": .optional(first?.targetClass),
            "aliasOnly": .flag(merged.allSatisfy(\.aliasOnly)),
            "references": .count(merged.reduce(0) { $0 + $1.references }),
            "file": .optional(place?.file),
            "line": .count(place?.line)
        ]
    }

    /// The edge's place; nil when no credited reference has one.
    private static func place(_ edge: CrossCheckReference.SyntaxEdge) -> CrossCheckFieldsModel.Place? {
        guard let file = edge.file, let line = edge.line else {
            return nil
        }
        return .init(file: file, line: line, column: nil)
    }

    /// The edges on one side only (§6.2.3): the index's are the rows with
    /// the bit `edge`.
    func edgeItems() -> [CrossCheckFieldsModel.Item] {
        let onIndex = rows(with: CrossCheckReference.Mask.edge)
        let onSyntax = Dictionary(grouping: productionEdges, by: Self.pair)
        let indexOnly = onIndex.filter { onSyntax[$0.key] == nil }.map { pair, merged in
            var fields = evidence(merged)
            fields["from"] = referrer(pair.source, rows: merged).value
            fields["to"] = .endpoint(endpoint(pair.target))
            fields["rows"] = .count(merged.count)
            return CrossCheckFieldsModel.Item(family: "edges", side: "index", fields: fields)
        }
        let syntaxOnly = onSyntax.filter { onIndex[$0.key] == nil }.map { pair, merged in
            var fields = Self.evidence(merged)
            fields["from"] = referrer(pair.source, rows: []).value
            fields["to"] = .endpoint(endpoint(pair.target))
            return CrossCheckFieldsModel.Item(family: "edges", side: "syntax", fields: fields)
        }
        return indexOnly + syntaxOnly
    }

    /// The referrers on one side only (§6.2.4), per production nominal
    /// type: the index's are the rows with the bit `sameTarget`.
    func referrerItems() -> [CrossCheckFieldsModel.Item] {
        let onIndex = rows(with: CrossCheckReference.Mask.sameTarget)
        let onSyntax = Set(productionEdges.filter { $0.target.key.isGroup == false }.map(Self.pair))
        let indexOnly = onIndex.filter { onSyntax.contains($0.key) == false }.map { pair, merged in
            var fields = evidence(merged)
            let source = referrer(pair.source, rows: merged)
            fields[source.name] = source.value
            fields["to"] = .endpoint(endpoint(pair.target))
            return CrossCheckFieldsModel.Item(family: "referrers", side: "index", fields: fields)
        }
        let syntaxOnly = onSyntax.filter { onIndex[$0] == nil }.map { pair in
            CrossCheckFieldsModel.Item(family: "referrers", side: "syntax", fields: [
                "from": referrer(pair.source, rows: []).value,
                "to": .endpoint(endpoint(pair.target))
            ])
        }
        return indexOnly + syntaxOnly
    }

    /// The rows with `bit`, by their pair.
    private func rows(with bit: Int) -> [Pair: [CrossCheckReference.TypeEdgeRow]] {
        Dictionary(grouping: facts.typeEdges.filter { $0.mask & bit != 0 }) { row in
            Pair(source: row.source.map { .type($0) } ?? .container(row.container ?? ""), target: row.target)
        }
    }

    /// The field of a referrer whose rows are `rows`, as §6.6 names it.
    private func referrer(
        _ source: Referrer,
        rows: [CrossCheckReference.TypeEdgeRow]
    ) -> (name: String, value: CrossCheckFieldsModel.Value) {
        switch source {
        case .container:
            ("fromContainer", .text(CrossCheckReference.container(of: rows)))

        case .type(let key):
            ("from", .endpoint(endpoint(key)))
        }
    }

    /// The fields `merged` rows give together: the bits any of them has, by
    /// name in bit order (§5.4), and the first place among them.
    private func evidence(
        _ merged: [CrossCheckReference.TypeEdgeRow]
    ) -> [String: CrossCheckFieldsModel.Value] {
        let bits = merged.reduce(0) { $0 | $1.mask }
        let places = merged.compactMap { row -> CrossCheckFieldsModel.Place? in
            guard let file = row.file, let line = row.line, let column = row.column else {
                return nil
            }
            return .init(file: file, line: line, column: column)
        }
        let first = places.min(by: CrossCheckFieldsModel.Place.precedes)
        return [
            "mask": .texts(CrossCheckReference.Mask.named.filter { bits & $0.bit != 0 }.map(\.name)),
            "file": .optional(first?.file),
            "line": .count(first?.line),
            "column": .count(first?.column)
        ]
    }
}
