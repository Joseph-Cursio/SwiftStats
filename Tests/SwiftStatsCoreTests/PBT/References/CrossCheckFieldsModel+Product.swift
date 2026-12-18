//
//  CrossCheckFieldsModel+Product.swift
//  SwiftStatsCoreTests
//
//  A product item in the model's plain form, so that the two compare as
//  values: each stored property under the name M7b's design §6.6 gives its
//  field. It copies and decides nothing, but that a target class the
//  model leaves undecided reads as undecided when it is one the model
//  names. `kind` and a module value's `explainedBy` are left out, as the
//  model doesn't give them.
//

@testable import SwiftStatsCore

/// Product items in the model's form.
extension CrossCheckFieldsModel {
    /// The items of `report`, in its order.
    static func items(of report: CrossCheckReport) -> [Item] {
        report.items.map(item)
    }

    /// The items of `report`, in its order, to compare with `expected`, the
    /// model's. Where an expected edge has an undecided class, the edge with
    /// its ends has it too, if its own class is among those; any other stays
    /// as it is, and differs.
    static func items(of report: CrossCheckReport, against expected: [Item]) -> [Item] {
        var undecided: [[Value?]: Value] = [:]
        for item in expected {
            if case .undecided = item.fields["targetClass"] {
                undecided[ends(of: item)] = item.fields["targetClass"]
            }
        }
        return items(of: report).map { item in
            guard let own = item.fields["targetClass"], case .undecided(let classes) = undecided[ends(of: item)],
                  classes.contains(where: { Value.optional($0) == own }) else {
                return item
            }
            let fields = item.fields.merging(["targetClass": .undecided(classes)]) { $1 }
            return Item(family: item.family, side: item.side, fields: fields)
        }
    }

    /// The two ends of an edge.
    private static func ends(of item: Item) -> [Value?] {
        [item.fields["from"], item.fields["to"]]
    }

    /// `item` in the model's form.
    static func item(_ item: CrossCheckItem) -> Item {
        Item(family: item.family.rawValue, side: item.side?.rawValue, fields: fields(of: item.detail))
    }

    /// The fields of an item with `detail`.
    private static func fields(of detail: CrossCheckItem.Detail) -> [String: Value] {
        switch detail {
        case .indexPair(let pair):
            fields(of: pair)

        case .syntaxPair(let pair):
            fields(of: pair)

        case .moduleValue(let value):
            [
                "module": .text(value.module),
                "value": .text(value.value),
                "syntax": value.syntax.map { .number($0) } ?? .null,
                "index": value.index.map { .number($0) } ?? .null
            ]

        case .indexEdge(let edge):
            fields(of: edge)

        case .syntaxEdge(let edge):
            fields(of: edge)

        case .indexReferrer(let referrer):
            fields(of: referrer)

        case .syntaxReferrer(let referrer):
            ["from": endpoint(referrer.source), "to": endpoint(referrer.target)]

        case .cycle(let cycle, _):
            [
                "members": .endpoints(cycle.members.map(plain)),
                "overlapping": .cycles(cycle.overlapping.map { $0.map(plain) })
            ]

        case .testModule(let module):
            ["module": .text(module.module), "syntaxEdges": .count(module.syntaxEdges)]
        }
    }

    /// The fields of an index-only pair.
    private static func fields(of pair: CrossCheckItem.IndexPair) -> [String: Value] {
        [
            "fromModule": .text(pair.fromModule),
            "toModule": .text(pair.toModule),
            "edgeKind": .text(pair.edgeKind),
            "references": .count(pair.references),
            "files": .count(pair.files)
        ]
    }

    /// The fields of a syntax-only pair.
    private static func fields(of pair: CrossCheckItem.SyntaxPair) -> [String: Value] {
        [
            "fromModule": .text(pair.fromModule),
            "toModule": .text(pair.toModule),
            "facts": .count(pair.facts),
            "conditionalFacts": .count(pair.conditionalFacts),
            "exportedFacts": .count(pair.exportedFacts),
            "conditions": .texts(pair.conditions),
            "files": .count(pair.files)
        ]
    }

    /// The fields of an index-only edge.
    private static func fields(of edge: CrossCheckIndexEdge) -> [String: Value] {
        [
            "from": endpoint(edge.source),
            "to": endpoint(edge.target),
            "rows": .count(edge.rows),
            "mask": .texts(edge.mask),
            "file": .optional(edge.file),
            "line": .count(edge.line),
            "column": .count(edge.column)
        ]
    }

    /// The fields of a syntax-only edge.
    private static func fields(of edge: CrossCheckSyntaxEdge) -> [String: Value] {
        [
            "from": endpoint(edge.source),
            "to": endpoint(edge.target),
            "kinds": .texts(edge.kinds),
            "targetClass": .optional(edge.targetClass),
            "aliasOnly": .flag(edge.aliasOnly),
            "references": .count(edge.references),
            "file": .optional(edge.file),
            "line": .count(edge.line)
        ]
    }

    /// The fields of an index-only referrer: `from`, `fromContainer`, or
    /// whichever of the two it has.
    private static func fields(of referrer: CrossCheckIndexReferrer) -> [String: Value] {
        var fields: [String: Value] = [
            "to": endpoint(referrer.target),
            "mask": .texts(referrer.mask),
            "file": .optional(referrer.file),
            "line": .count(referrer.line),
            "column": .count(referrer.column)
        ]
        fields["from"] = referrer.source.map(endpoint)
        fields["fromContainer"] = referrer.fromContainer.map(Value.text)
        return fields
    }

    /// `endpoint` as a field's value.
    private static func endpoint(_ endpoint: CrossCheckEndpoint) -> Value {
        .endpoint(plain(endpoint))
    }

    /// `endpoint` in the model's form.
    private static func plain(_ endpoint: CrossCheckEndpoint) -> Endpoint {
        Endpoint(
            module: endpoint.module,
            typePath: endpoint.typePath,
            typeFile: endpoint.typeFile,
            kindClass: endpoint.kindClass.rawValue,
            localTo: endpoint.localTo,
            sharedBy: endpoint.sharedBy
        )
    }
}
