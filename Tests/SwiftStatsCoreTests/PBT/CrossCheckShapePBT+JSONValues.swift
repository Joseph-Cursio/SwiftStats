//
//  CrossCheckShapePBT+JSONValues.swift
//  SwiftStatsCoreTests
//
//  Whether each field of a cross-check's block holds in its JSON what
//  design §6.6 gives its name (M7b): `from` the type that refers, `to` the
//  one it names, and so on for each item, end and explaining pair, and for
//  the block's reason, agreements and pairs left out. Reading the JSON back
//  can't show two names exchanged, since the reader exchanges them again.
//  The table below says which of the block's values each name stands for;
//  `writtenValuesJSON` checks it, and the product, against a JSON text
//  written by hand for a block that has no value twice.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension CrossCheckShapePBT {
    /// How many wrong fields one failure names.
    private static let shownFields = 3

    /// `value` as the JSON has it: null when it is missing.
    private static func orNull(_ value: Any?) -> Any {
        value ?? NSNull()
    }

    /// The fields of `endpoint` (§6.6's endpoints): `localTo` and `sharedBy`
    /// are left out when it has none.
    private static func fields(of endpoint: CrossCheckEndpoint) -> [String: Any] {
        var fields: [String: Any] = [
            "module": endpoint.module,
            "typePath": endpoint.typePath,
            "typeFile": endpoint.typeFile,
            "kindClass": endpoint.kindClass == .group ? "extensionGroup" : "nominal"
        ]
        fields["localTo"] = endpoint.localTo
        fields["sharedBy"] = endpoint.sharedBy
        return fields
    }

    /// The fields of a module pair's item, or of a module value's or a test
    /// target's (§6.6's table); none for an item between types.
    private static func moduleFields(of detail: CrossCheckItem.Detail) -> [String: Any] {
        switch detail {
        case .indexPair(let pair):
            [
                "fromModule": pair.fromModule, "toModule": pair.toModule, "edgeKind": pair.edgeKind,
                "references": orNull(pair.references), "files": pair.files
            ]

        case .syntaxPair(let pair):
            [
                "fromModule": pair.fromModule, "toModule": pair.toModule, "facts": pair.facts,
                "conditionalFacts": pair.conditionalFacts, "exportedFacts": pair.exportedFacts,
                "conditions": pair.conditions, "files": pair.files
            ]

        case .moduleValue(let value):
            [
                "module": value.module, "value": value.value, "syntax": orNull(value.syntax),
                "index": orNull(value.index), "explainedBy": value.explainedBy.map { pair in
                    ["fromModule": pair.fromModule, "toModule": pair.toModule, "side": pair.side.rawValue]
                }
            ]

        case .testModule(let module):
            ["module": module.module, "syntaxEdges": module.syntaxEdges]

        default:
            [:]
        }
    }

    /// The fields of an edge's, a referrer's or a cycle's item (§6.6's
    /// table); none for an item between modules. A referrer has `from` or
    /// `fromContainer`, the one it has a value for.
    private static func typeFields(of detail: CrossCheckItem.Detail) -> [String: Any] {
        switch detail {
        case .indexEdge(let edge):
            return [
                "from": fields(of: edge.source), "to": fields(of: edge.target), "rows": edge.rows, "mask": edge.mask,
                "file": orNull(edge.file), "line": orNull(edge.line), "column": orNull(edge.column)
            ]

        case .syntaxEdge(let edge):
            return [
                "from": fields(of: edge.source), "to": fields(of: edge.target), "kinds": edge.kinds,
                "targetClass": orNull(edge.targetClass), "aliasOnly": edge.aliasOnly, "references": edge.references,
                "file": orNull(edge.file), "line": orNull(edge.line)
            ]

        case .indexReferrer(let referrer):
            var fields: [String: Any] = [
                "to": fields(of: referrer.target), "mask": referrer.mask, "file": orNull(referrer.file),
                "line": orNull(referrer.line), "column": orNull(referrer.column)
            ]
            fields["from"] = referrer.source.map { Self.fields(of: $0) }
            fields["fromContainer"] = referrer.fromContainer
            return fields

        case .syntaxReferrer(let referrer):
            return ["to": fields(of: referrer.target), "from": fields(of: referrer.source)]

        case .cycle(let cycle, _):
            return [
                "members": cycle.members.map { fields(of: $0) },
                "overlapping": cycle.overlapping.map { members in members.map { fields(of: $0) } }
            ]

        default:
            return [:]
        }
    }

    /// The fields of `block` that reading brings back, but for its items.
    private static func ownFields(of block: CrossCheckReport) -> [String: Any] {
        [
            "notCompared": orNull(block.notCompared.map { ["reason": $0.reason.rawValue, "text": $0.text] }),
            "agreements": block.agreements.map { ["family": $0.family.rawValue, "count": $0.count] },
            "excluded": orNull(block.excluded.map { pairs in
                ["selfPairs": pairs.selfPairs, "implicitModulePairs": pairs.implicitModulePairs]
            })
        ]
    }

    /// The fields of `object` that don't hold what `expected` has under
    /// their name, each with what it holds; one that isn't there counts.
    private static func apart(_ object: [String: Any], _ expected: [String: Any]) -> [String] {
        expected.keys.sorted().compactMap { name in
            let (found, value) = (object[name] as? NSObject, expected[name] as? NSObject)
            return found == value ? nil : "\(name) is \(found?.description ?? "left out")"
        }
    }

    /// Where `written`, the JSON of `block`, doesn't hold under a field's
    /// name what §6.6 gives that name: in the block, then in its items.
    static func valueFailures(_ written: [String: Any], of block: CrossCheckReport) -> [String] {
        let items = written["items"] as? [[String: Any]] ?? []
        guard items.count == block.items.count else {
            return ["\(items.count) items are written of \(block.items.count)"]
        }
        let wrong = zip(items, block.items).flatMap { object, item in
            let listing = CrossCheckListing(item)
            var expected = moduleFields(of: item.detail).merging(typeFields(of: item.detail)) { $1 }
            expected["family"] = listing.family
            expected["kind"] = listing.kind
            expected["side"] = orNull(listing.side)
            return apart(object, expected).map { "\(listing): \($0)" }
        }
        return Array((apart(written, ownFields(of: block)) + wrong).prefix(shownFields))
    }
}
