//
//  CrossCheckShapeTests+Keys.swift
//  SwiftStatsCoreTests
//
//  `CrossCheckShape`'s JSON keys and fixed lists against the M7b design's
//  §6.4 and §6.6, read by hand (M7b PBT round 2, design §4.1).
//

import Testing

extension CrossCheckShapeTests {
    /// The keys every endpoint has.
    private static let parts: Set<String> = ["module", "typePath", "typeFile", "kindClass"]

    /// The fields of the only form of `family` on `side`, beside the three
    /// every item has; empty when there isn't exactly one with all three.
    private static func fields(_ family: String, _ side: String?) -> [String] {
        let forms = CrossCheckShape.itemForms(family: family, side: side)
        let every: Set<String> = ["family", "kind", "side"]
        return forms.count == 1 && forms[0].isSuperset(of: every) ? forms[0].subtracting(every).sorted() : []
    }

    @Test("""
        an endpoint has localTo when one syntax type alone holds its key and is local, and sharedBy when two syntax \
        types or two USRs hold it, so both when a lone local type has two USRs; a key nothing holds has neither
        """)
    func endpoints() {
        let keys = ["Plain", "Local", "Twins", "Variant", "IndexTwins", "Both", "Unheld"].map { Self.key("Alpha", $0) }
        let array = Self.group("Alpha", "Both")
        let held = [
            Self.identity(keys[0], in: ""), Self.identity(keys[1], in: "run"),
            Self.identity(keys[2], in: "first"), Self.identity(keys[2], in: "second"),
            Self.identity(keys[3], in: "run"), Self.identity(keys[5], in: ""), Self.identity(array, in: "")
        ]
        var facts = Self.facts()
        facts.syntaxTypes = held.map { .init(identity: $0, isTest: false, file: "Sources/Alpha/Types.swift", line: 1) }
        facts.indexTypes = [
            Self.indexType(keys[0], usr: "s:Plain", cycle: nil), Self.indexType(keys[1], usr: "s:Local", cycle: nil),
            Self.indexType(keys[3], usr: "s:Variant", cycle: nil), Self.indexType(keys[3], usr: "s:Other", cycle: nil),
            Self.indexType(keys[4], usr: "s:Twin", cycle: nil), Self.indexType(keys[4], usr: "s:Twin2", cycle: nil),
            Self.indexType(keys[5], usr: "s:Both", cycle: nil)
        ]
        let holders = CrossCheckShape.Holders(facts)
        let extras = keys.map { holders.keys(of: $0, localTo: nil).subtracting(Self.parts) }
        #expect(extras == [[], ["localTo"], ["sharedBy"], ["localTo", "sharedBy"], ["sharedBy"], [], []])
        // A group shares no key with the type of its path.
        #expect(holders.keys(of: array, localTo: nil) == Self.parts)
    }

    @Test("""
        every (family, side) of §6.6's table has its fields with family, kind and side, an index referrer two \
        forms, and no other side of a family has any
        """)
    func items() {
        #expect(Self.fields("modulePairs", "index") == ["edgeKind", "files", "fromModule", "references", "toModule"])
        #expect(Self.fields("modulePairs", "syntax") == [
            "conditionalFacts", "conditions", "exportedFacts", "facts", "files", "fromModule", "toModule"
        ])
        #expect(Self.fields("moduleValues", nil) == ["explainedBy", "index", "module", "syntax", "value"])
        #expect(Self.fields("edges", "index") == ["column", "file", "from", "line", "mask", "rows", "to"])
        #expect(Self.fields("edges", "syntax") == [
            "aliasOnly", "file", "from", "kinds", "line", "references", "targetClass", "to"
        ])
        #expect(Self.fields("referrers", "syntax") == ["from", "to"])
        #expect(Self.fields("cycles", "index") == ["members", "overlapping"])
        #expect(Self.fields("cycles", "syntax") == ["members", "overlapping"])
        #expect(Self.fields("testModules", "syntax") == ["module", "syntaxEdges"])

        let place: Set<String> = ["family", "kind", "side", "to", "mask", "file", "line", "column"]
        #expect(CrossCheckShape.itemForms(family: "referrers", side: "index") == [
            place.union(["from"]), place.union(["fromContainer"])
        ])
        #expect(CrossCheckShape.itemForms(family: "testModules", side: "index").isEmpty)
        #expect(CrossCheckShape.itemForms(family: "moduleValues", side: "syntax").isEmpty)
        #expect(CrossCheckShape.itemForms(family: "edges", side: nil).isEmpty)
    }

    @Test("""
        the list of kinds is §6.3's 28 and unclassified, and notProducedInM7b its seven fan-out rows in list order
        """)
    func fixedLists() {
        let kinds = CrossCheckShape.kindList
        #expect(kinds.count == 29 && Set(kinds).count == 29)
        // §6.3's table numbers these rows.
        #expect(kinds[6] == "crossModule" && kinds[12] == "localTypePlacement" && kinds[15] == "attributeName")
        #expect(kinds[16] == "ownerlessReferrer" && kinds[24] == "typealiasExpansion" && kinds[28] == "unclassified")
        let rows = [18, 19, 20, 23, 24, 26, 28]
        #expect(CrossCheckShape.notProducedInM7b == rows.map { kinds[$0 - 1] })
    }

    /// Each phrase of §6.4 and the columns §2's tables give it, read by hand.
    @Test("""
        noIndexCounterpart is §6.4's values in its order: 16 per function, 24 per type and 3 per module, each once, \
        and no value that is compared
        """)
    func noIndexCounterpart() {
        let function = [
            // "fan-out and its side counts, `byReceiver`, distinct base names, macro expansions"
            ["fanOut", "fanOutImplicitMember", "fanOutChained", "byReceiver", "distinctBaseNames", "macroExpansions"],
            // "the parameter extras": §2.1's "the five counts SwiftStats lacks"
            [
                "defaultedParameters", "variadicParameters", "inoutParameters", "closureParameters",
                "escapingClosureParameters"
            ],
            // "global, static and singleton references"
            ["globalRefs", "mutableGlobalRefs", "staticRefs", "mutableStaticRefs", "singletonRefs"]
        ]
        let type = [
            // "the sizes": §2.3's rows from `sizes`
            [
                "nom", "instanceMembers", "staticMembers", "initialisers", "computedProperties", "subscripts", "noa",
                "caseCount"
            ],
            // "WMC, LCOM4 and its null reasons"
            ["wmcCognitive", "wmcDecisions", "wmcIsDefaults", "lcom4", "lcom4NullReason"],
            // "the `ce` split (concrete, protocol, view, namespace), `ceFamily`, `internalRefs`"
            ["ceConcrete", "ceProtocol", "ceView", "ceNamespace", "ceFamily", "internalRefs"],
            // "external and platform name counts, unresolved and ambiguous names, `hasKnownAttachedMacro`"
            [
                "externalNameCount", "platformNameCount", "unresolvedTypeRefs", "ambiguousTypeRefs",
                "hasKnownAttachedMacro"
            ]
        ]
        // "`ceWithReexports` and `caWithReexports`; import conditions"
        let module = ["ceWithReexports", "caWithReexports", "conditions"]
        let values = CrossCheckShape.noIndexCounterpart

        #expect(function.joined().count == 16 && type.joined().count == 24)
        #expect(values == Array((function + type).joined()) + module)
        #expect(values.count == 43 && Set(values).count == 43)
        // ce as a whole is compared (§6.2.3); only its split isn't.
        #expect(Set(values).isDisjoint(with: ["ceTotal", "caWithinModule"] + CrossCheckShape.valueList))
    }
}
