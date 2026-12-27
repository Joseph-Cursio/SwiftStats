//
//  CrossCheckShapePBT+JSONKeys.swift
//  SwiftStatsCoreTests
//
//  Whether the JSON of a cross-check's block has exactly design §6.6's
//  fields (M7b), read from the written objects' keys against
//  `CrossCheckShape`'s sets: the block's own, those of `notCompared`,
//  `excluded` and the entries of its lists, each item's by family and side,
//  and each endpoint's by how many types hold its key. A field whose value
//  is missing is written as null, so it has a key all the same. The lists
//  that reading doesn't bring back (the counts and the two fixed ones) are
//  compared by value, since no round trip shows them wrong.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension CrossCheckShapePBT {
    /// How many wrong objects one failure names.
    private static let shownObjects = 3

    /// The objects of `list`, a JSON value; none when it is no list of them.
    private static func objects(_ list: Any?) -> [[String: Any]] {
        list as? [[String: Any]] ?? []
    }

    /// What is wrong with the keys of `object`, `what`'s, which should be one
    /// of `forms`; nil when they are.
    private static func stray(_ object: [String: Any], _ what: String, _ forms: [Set<String>]) -> String? {
        let keys = Set(object.keys)
        guard forms.contains(keys) == false else {
            return nil
        }
        let apart = { (form: Set<String>) in form.symmetricDifference(keys).count }
        guard let form = forms.min(by: { apart($0) < apart($1) }) else {
            return "\(what) is none of §6.6"
        }
        let (extra, missing) = (keys.subtracting(form).sorted(), form.subtracting(keys).sorted())
        return "\(what) has \(extra) too many and lacks \(missing)"
    }

    /// The endpoints `item` writes: an edge's or a referrer's ends, or a
    /// cycle's members and those of the cycles it overlaps.
    private static func endpoints(_ item: [String: Any]) -> [[String: Any]] {
        let ends = ["from", "to"].compactMap { item[$0] as? [String: Any] }
        let overlapping = (item["overlapping"] as? [Any] ?? []).flatMap { objects($0) }
        return ends + objects(item["members"]) + overlapping
    }

    /// What is wrong with the keys of `endpoint`, a type `holders` hold.
    private static func stray(endpoint: [String: Any], _ holders: CrossCheckShape.Holders) -> String? {
        let text = { (name: String) in endpoint[name] as? String ?? "no text" }
        let key = CrossCheckReference.Key(
            module: text("module"),
            typePath: text("typePath"),
            typeFile: text("typeFile"),
            isGroup: text("kindClass") == "extensionGroup"
        )
        let keys = holders.keys(of: key, localTo: endpoint["localTo"] as? String)
        return stray(endpoint, "endpoint \(key.parts)", [keys])
    }

    /// What is wrong with the keys of `item`, of its endpoints and of the
    /// pairs that explain it.
    private static func strays(item: [String: Any], _ holders: CrossCheckShape.Holders) -> [String] {
        let family = item["family"] as? String ?? "no family"
        let side = item["side"] as? String
        let forms = CrossCheckShape.itemForms(family: family, side: side)
        let own = stray(item, "\(family) item on \(side ?? "no side")", forms)
        let explaining = objects(item["explainedBy"]).map { pair in
            stray(pair, "explanation", [CrossCheckShape.explanationKeys])
        }
        return ([own] + endpoints(item).map { stray(endpoint: $0, holders) } + explaining).compactMap(\.self)
    }

    /// What in `written`, the JSON of a block made from `facts`, hasn't
    /// exactly the keys §6.6 gives it.
    static func keyFailures(_ written: [String: Any], _ facts: CrossCheckReference.Facts) -> [String] {
        let holders = CrossCheckShape.Holders(facts)
        let parts = [
            ("notCompared", CrossCheckShape.notComparedKeys), ("excluded", CrossCheckShape.excludedKeys)
        ]
        let lists = [
            ("agreements", CrossCheckShape.agreementKeys), ("counts", CrossCheckShape.countKeys),
            ("countsBySide", CrossCheckShape.sideCountKeys)
        ]
        let block = [stray(written, "the block", [CrossCheckShape.blockKeys])]
            + parts.map { name, keys in (written[name] as? [String: Any]).flatMap { stray($0, name, [keys]) } }
            + lists.flatMap { name, keys in objects(written[name]).map { stray($0, "\(name) entry", [keys]) } }
        let items = objects(written["items"]).flatMap { strays(item: $0, holders) }
        return Array((block.compactMap(\.self) + items).prefix(shownObjects))
    }

    /// Where the lists of `written`, `block`'s JSON, that no reading brings
    /// back differ from the shape's over the block's items.
    static func derivedFailures(_ written: [String: Any], of block: CrossCheckReport) -> [String] {
        let items = block.items.map(CrossCheckListing.init)
        let isCompared = block.notCompared == nil
        let spelled = { (entry: [String: Any]) in
            ["kind", "family", "side", "count"].map { name in
                entry[name].map { $0 is NSNull ? "-" : "\($0)" } ?? "no \(name)"
            }
        }
        let counts = (isCompared ? CrossCheckShape.counts(of: items) : []).map { entry in
            [entry.kind, "no family", "no side", "\(entry.count)"]
        }
        let sides = CrossCheckShape.countsBySide(of: items).map { entry in
            [entry.kind, entry.family, entry.side ?? "-", "\(entry.count)"]
        }
        let apart = [
            "counts": objects(written["counts"]).map(spelled) != counts,
            "countsBySide": objects(written["countsBySide"]).map(spelled) != sides,
            "notProducedInM7b": written["notProducedInM7b"] as? [String] != CrossCheckShape.notProducedInM7b,
            "noIndexCounterpart": written["noIndexCounterpart"] as? [String] != CrossCheckShape.noIndexCounterpart
        ]
        return apart.filter(\.value).keys.sorted().map { "\($0) isn't written as the items and the lists have it" }
    }

    /// The fields `written`'s items write as null, each as "family side
    /// field".
    static func nullFields(_ written: [String: Any]) -> Set<String> {
        Set(objects(written["items"]).flatMap { item in
            item.filter { $0.value is NSNull }.keys.map { field in
                "\(item["family"] ?? "-") \(item["side"] as? String ?? "-") \(field)"
            }
        })
    }
}
