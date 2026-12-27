//
//  CrossCheckShape+Keys.swift
//  SwiftStatsCoreTests
//
//  The JSON keys design §6.6 gives the cross-check's block, its items per
//  (family, side) and their endpoints (M7b PBT round 2, R2.16). Written
//  from §6.6 alone (see `CrossCheckShape.swift`). A key whose value is null
//  is written, as §6.6 shows `notCompared`, `excluded` and `side`; the keys
//  §6.6 makes conditional (`localTo`, `sharedBy`, and an index referrer's
//  `from` or `fromContainer`) are there or not.
//

/// The JSON keys.
extension CrossCheckShape {
    /// A family and a side its items have.
    private struct Slot: Hashable {
        /// The family.
        let family: String
        /// The side; nil for module values.
        let side: String?
    }

    /// How many syntax types and USRs hold each endpoint key, and which
    /// keys a lone local type holds.
    struct Holders {
        /// The distinct syntax types under each key.
        private let syntax: [CrossCheckReference.Key: Set<CrossCheckReference.Identity>]
        /// The distinct USRs under each key.
        private let index: [CrossCheckReference.Key: Set<[UInt8]>]

        /// The holders in `facts`.
        init(_ facts: CrossCheckReference.Facts) {
            syntax = Dictionary(grouping: facts.syntaxTypes.map(\.identity), by: \.key).mapValues(Set.init)
            index = Dictionary(grouping: facts.indexTypes, by: \.key).mapValues { Set($0.map { Array($0.usr.utf8) }) }
        }

        /// The JSON keys of the endpoint `key` (§6.6): the four parts,
        /// `localTo` when exactly one syntax type holds it and that type is
        /// local, and `sharedBy` when several syntax types, or several
        /// USRs, do. A type both sides name the function of is held by its
        /// key with that function, `localTo`.
        func keys(of key: CrossCheckReference.Key, localTo: String?) -> Set<String> {
            var keys = endpointKeys
            var own = key
            own.localTo = localTo ?? ""
            let held = syntax[own] == nil ? key : own
            let types = syntax[held, default: []]
            if types.count == 1, types.allSatisfy({ $0.localTo.isEmpty == false }) {
                keys.insert("localTo")
            }
            if types.count > 1 || index[held, default: []].count > 1 {
                keys.insert("sharedBy")
            }
            return keys
        }
    }

    /// The block's own keys.
    static let blockKeys: Set<String> = [
        "notCompared", "agreements", "excluded", "counts", "countsBySide", "notProducedInM7b", "items",
        "noIndexCounterpart"
    ]
    /// The keys of `notCompared`, when it isn't null.
    static let notComparedKeys: Set<String> = ["reason", "text"]
    /// The keys of an entry of `agreements`.
    static let agreementKeys: Set<String> = ["family", "count"]
    /// The keys of `excluded`, when it isn't null.
    static let excludedKeys: Set<String> = ["selfPairs", "implicitModulePairs"]
    /// The keys of an entry of `counts`.
    static let countKeys: Set<String> = ["kind", "count"]
    /// The keys of an entry of `countsBySide`.
    static let sideCountKeys: Set<String> = ["kind", "family", "side", "count"]
    /// The keys of an entry of `explainedBy`.
    static let explanationKeys: Set<String> = ["fromModule", "toModule", "side"]
    /// The keys every endpoint has.
    static let endpointKeys: Set<String> = ["module", "typePath", "typeFile", "kindClass"]
    /// The keys every item has.
    static let itemKeys: Set<String> = ["family", "kind", "side"]

    /// §6.6's item fields, beside `itemKeys`: one set for each form.
    private static let fields: [Slot: [Set<String>]] = [
        Slot(family: "modulePairs", side: "index"): [["fromModule", "toModule", "edgeKind", "references", "files"]],
        Slot(family: "modulePairs", side: "syntax"): [
            ["fromModule", "toModule", "facts", "conditionalFacts", "exportedFacts", "conditions", "files"]
        ],
        Slot(family: "moduleValues", side: nil): [["module", "value", "syntax", "index", "explainedBy"]],
        Slot(family: "edges", side: "index"): [["from", "to", "rows", "mask", "file", "line", "column"]],
        Slot(family: "edges", side: "syntax"): [
            ["from", "to", "kinds", "targetClass", "aliasOnly", "references", "file", "line"]
        ],
        Slot(family: "referrers", side: "index"): [
            ["to", "from", "mask", "file", "line", "column"],
            ["to", "fromContainer", "mask", "file", "line", "column"]
        ],
        Slot(family: "referrers", side: "syntax"): [["to", "from"]],
        Slot(family: "cycles", side: "index"): [["members", "overlapping"]],
        Slot(family: "cycles", side: "syntax"): [["members", "overlapping"]],
        Slot(family: "testModules", side: "syntax"): [["module", "syntaxEdges"]]
    ]

    /// The key sets an item of `family` on `side` may have: one, or an
    /// index referrer's two, an owner's and a container's. None when §6.6
    /// gives the family no item on that side.
    static func itemForms(family: String, side: String?) -> [Set<String>] {
        fields[Slot(family: family, side: side), default: []].map { $0.union(itemKeys) }
    }
}
