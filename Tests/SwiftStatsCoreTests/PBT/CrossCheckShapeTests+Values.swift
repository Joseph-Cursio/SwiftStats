//
//  CrossCheckShapeTests+Values.swift
//  SwiftStatsCoreTests
//
//  `CrossCheckShape`'s module values on hand-worked facts (M7b PBT round
//  2, design §4.1), worked out from the M7b design's §6.2.2 and §6.3.1.
//

import Testing

extension CrossCheckShapeTests {
    /// Alpha's imports in `consistent()`: Beta, Kit and Foundation.
    private static let alphaImports = 3
    /// Its production importers there: Beta and Plug.
    private static let alphaImporters = 2
    /// Its instability there: one package import, over it and the importers.
    private static let alphaInstability = 1 / Double(1 + alphaImporters)
    /// Beta's instability there: one package import and one importer.
    private static let betaInstability = 0.5

    /// Stored module values.
    static func stored(
        ceAll: Int,
        cePackage: Int,
        caDirect: Int,
        caTests: Int,
        instability: Double?
    ) -> CrossCheckReference.ModuleValues {
        CrossCheckReference.ModuleValues(
            ceAll: ceAll,
            cePackage: cePackage,
            caDirect: caDirect,
            caTests: caTests,
            instability: instability
        )
    }

    /// A one-sided pair.
    static func feed(_ source: String, _ target: String, _ side: String) -> CrossCheckShape.Feed {
        CrossCheckShape.Feed(source: source, target: target, side: side)
    }

    /// The value `name` of `module` in `facts`.
    static func value(
        _ facts: CrossCheckReference.Facts,
        _ module: String,
        _ name: String
    ) throws -> CrossCheckShape.Value {
        let values = CrossCheckShape.moduleValues(facts).filter { $0.module == module && $0.name == name }
        #expect(values.count == 1)
        return try #require(values.first)
    }

    /// Facts whose syntax values are those of their pairs. Both sides have
    /// Alpha → Beta and Kit, Beta → Alpha and AlphaTests → Alpha; only
    /// syntax has Alpha → Foundation and Plug → Alpha, and only the index
    /// Gamma → Alpha.
    private static func consistent() -> CrossCheckReference.Facts {
        var facts = facts()
        facts.syntaxPairs = [
            pair("Alpha", "Beta", facts: 1), pair("Alpha", "Kit", facts: 1), pair("Alpha", "Foundation", facts: 1),
            pair("Beta", "Alpha", facts: 1), pair("AlphaTests", "Alpha", facts: 1), pair("Plug", "Alpha", facts: 1),
            pair("Alpha", "Alpha", facts: 1), pair("Alpha", "Swift", facts: 1)
        ]
        facts.moduleEdges = [
            moduleEdge("Alpha", "Beta", isPackage: true), moduleEdge("Alpha", "Kit", isPackage: false),
            moduleEdge("Beta", "Alpha", isPackage: true), moduleEdge("AlphaTests", "Alpha", isPackage: true),
            moduleEdge("Gamma", "Alpha", isPackage: true)
        ]
        facts.syntaxValues = [
            "Alpha": stored(
                ceAll: alphaImports,
                cePackage: 1,
                caDirect: alphaImporters,
                caTests: 1,
                instability: alphaInstability
            ),
            "AlphaTests": stored(ceAll: 1, cePackage: 1, caDirect: 0, caTests: 0, instability: 1),
            "Beta": stored(ceAll: 1, cePackage: 1, caDirect: 1, caTests: 0, instability: betaInstability),
            "Gamma": stored(ceAll: 0, cePackage: 0, caDirect: 0, caTests: 0, instability: nil),
            "Plug": stored(ceAll: 1, cePackage: 1, caDirect: 0, caTests: 0, instability: 1)
        ]
        return facts
    }

    @Test("""
        the index side counts a module's targets, its package edges, and the production and test modules with a \
        package edge into it; each target has five values in §6.6's order, and the equal ones agree
        """)
    func indexValues() {
        let facts = Self.consistent()
        let values = CrossCheckShape.moduleValues(facts)
        let index = Dictionary(grouping: values, by: \.module).mapValues { $0.map(\.index) }
        #expect(values.prefix(5).map(\.name) == ["ceAll", "cePackage", "caDirect", "caTests", "instability"])
        #expect(index == [
            // Beta and Kit; Beta; Beta and Gamma; AlphaTests; 1 / (2 + 1).
            "Alpha": [2, 1, 2, 1, 1.0 / 3.0],
            "AlphaTests": [1, 1, 0, 0, 1],
            "Beta": [1, 1, 1, 0, 0.5],
            "Gamma": [1, 1, 0, 0, 1],
            "Plug": [0, 0, 0, 0, nil]
        ])
        let items = values.filter { $0.agrees == false }.map { "\($0.module).\($0.name)" }
        #expect(items == [
            "Alpha.ceAll", "Gamma.ceAll", "Gamma.cePackage", "Gamma.instability",
            "Plug.ceAll", "Plug.cePackage", "Plug.instability"
        ])
        // 25 values less those 7.
        #expect(Self.agreements(facts, "moduleValues") == 18)
    }

    @Test("""
        a value's feeds are the one-sided pairs that feed it, never a self or implicit pair; a difference \
        they give whole is explained, a syntax-only pair adding one and an index-only pair taking one
        """)
    func feeds() throws {
        let facts = Self.consistent()
        let ceAll = try Self.value(facts, "Alpha", "ceAll")
        #expect(ceAll.feeds == [Self.feed("Alpha", "Foundation", "syntax")] && ceAll.explained)
        let gamma = try Self.value(facts, "Gamma", "cePackage")
        #expect(gamma.feeds == [Self.feed("Gamma", "Alpha", "index")] && gamma.explained)
        // One pair in on each side: they cancel, and the value agrees.
        let caDirect = try Self.value(facts, "Alpha", "caDirect")
        #expect(caDirect.feeds == [Self.feed("Plug", "Alpha", "syntax"), Self.feed("Gamma", "Alpha", "index")])
        #expect(caDirect.agrees)
        // Foundation is no target, and every importer agrees.
        #expect(try Self.value(facts, "Alpha", "cePackage").feeds.isEmpty)
        #expect(try Self.value(facts, "Alpha", "caTests").feeds.isEmpty)
        // Nil on one side only.
        let instability = try Self.value(facts, "Gamma", "instability")
        #expect(instability.syntax == nil && instability.index == 1)
        #expect(instability.feeds == [Self.feed("Gamma", "Alpha", "index")] && instability.explained)
    }

    @Test("a test module's one-sided import feeds caTests, not caDirect, and not the instability")
    func testImporter() throws {
        var facts = Self.facts()
        facts.syntaxPairs = [Self.pair("AlphaTests", "Beta", facts: 1)]
        facts.syntaxValues = ["Beta": Self.stored(ceAll: 0, cePackage: 0, caDirect: 0, caTests: 1, instability: nil)]
        let caTests = try Self.value(facts, "Beta", "caTests")
        #expect(caTests.feeds == [Self.feed("AlphaTests", "Beta", "syntax")] && caTests.explained)
        let caDirect = try Self.value(facts, "Beta", "caDirect")
        #expect(caDirect.agrees && caDirect.feeds.isEmpty && caDirect.explained == false)
        let instability = try Self.value(facts, "Beta", "instability")
        #expect(instability.agrees && instability.feeds.isEmpty)
    }

    @Test("""
        a difference the pairs don't give whole isn't explained, though they are still listed; one no pair feeds \
        isn't; and neither is an instability with such a part, though the other is explained; a target with no \
        stored values has none
        """)
    func unexplained() throws {
        var facts = Self.facts()
        facts.syntaxPairs = [Self.pair("Alpha", "Foundation", facts: 1), Self.pair("Beta", "Alpha", facts: 1)]
        facts.syntaxValues = ["Alpha": Self.stored(ceAll: 5, cePackage: 1, caDirect: 1, caTests: 0, instability: 0.5)]
        let ceAll = try Self.value(facts, "Alpha", "ceAll")
        #expect(ceAll.feeds == [Self.feed("Alpha", "Foundation", "syntax")] && ceAll.explained == false)
        let cePackage = try Self.value(facts, "Alpha", "cePackage")
        #expect(cePackage.feeds.isEmpty && cePackage.explained == false)
        #expect(try Self.value(facts, "Alpha", "caDirect").explained)
        let instability = try Self.value(facts, "Alpha", "instability")
        #expect(instability.feeds == [Self.feed("Beta", "Alpha", "syntax")] && instability.explained == false)
        #expect(CrossCheckShape.moduleValues(facts).allSatisfy { $0.module == "Alpha" })
    }

    @Test("""
        a classed value's explainedBy is its feeds; one they don't give whole, or fed by an unclassified pair, is \
        unclassified with none, and so is an instability with such a part
        """)
    func explainedBy() throws {
        let facts = Self.consistent()
        let gamma = try ["ceAll", "cePackage", "instability"].map { try Self.value(facts, "Gamma", $0) }
        let fed = Self.feed("Gamma", "Alpha", "index")
        let others: Set = [Self.feed("Plug", "Alpha", "syntax")]
        #expect(gamma.allSatisfy { $0.isClassed(open: others) && $0.explainedBy(open: others) == [fed] })
        #expect(gamma.allSatisfy { $0.isClassed(open: [fed]) == false && $0.explainedBy(open: [fed]).isEmpty })
        var short = facts
        short.syntaxPairs.append(Self.pair("Alpha", "Darwin", facts: 1))
        let ceAll = try Self.value(short, "Alpha", "ceAll")
        #expect(ceAll.feeds.count == 2 && ceAll.isClassed(open: []) == false && ceAll.explainedBy(open: []).isEmpty)
    }

    @Test("""
        an instability is explained by the parts that are items alone: pairs that cancel in an equal cePackage \
        aren't among its feeds
        """)
    func instabilityParts() throws {
        var facts = Self.facts()
        facts.syntaxPairs = [Self.pair("Alpha", "Gamma", facts: 1), Self.pair("Beta", "Alpha", facts: 1)]
        facts.moduleEdges = [Self.moduleEdge("Alpha", "Beta", isPackage: true)]
        facts.syntaxValues = ["Alpha": Self.stored(ceAll: 1, cePackage: 1, caDirect: 1, caTests: 0, instability: 0.5)]
        let cePackage = try Self.value(facts, "Alpha", "cePackage")
        #expect(cePackage.agrees && cePackage.feeds.count == 2)
        let instability = try Self.value(facts, "Alpha", "instability")
        #expect(instability.index == 1 && instability.explained)
        #expect(instability.feeds == [Self.feed("Beta", "Alpha", "syntax")])
    }

    @Test("""
        a package edge to a target the facts don't list counts in ceAll and feeds it, and does neither for \
        cePackage; and a module with an edge of each kind counts once in ceAll
        """)
    func packageEdges() throws {
        var facts = Self.facts()
        facts.moduleEdges = [
            Self.moduleEdge("Alpha", "Assets", isPackage: true), Self.moduleEdge("Alpha", "Assets", isPackage: false)
        ]
        facts.syntaxValues = ["Alpha": Self.stored(ceAll: 0, cePackage: 0, caDirect: 0, caTests: 0, instability: nil)]
        let ceAll = try Self.value(facts, "Alpha", "ceAll")
        #expect(ceAll.index == 1 && ceAll.explained)
        #expect(ceAll.feeds == [Self.feed("Alpha", "Assets", "index")])
        let cePackage = try Self.value(facts, "Alpha", "cePackage")
        #expect(cePackage.index == 0 && cePackage.agrees && cePackage.feeds.isEmpty)
        #expect(try Self.value(facts, "Alpha", "instability").agrees)
    }

    @Test("values agree by their bits: an instability of -0 isn't 0, and two nil ones agree")
    func bitPatterns() throws {
        var facts = Self.facts()
        facts.syntaxPairs = [Self.pair("Beta", "Alpha", facts: 1)]
        facts.moduleEdges = [Self.moduleEdge("Beta", "Alpha", isPackage: true)]
        facts.syntaxValues = [
            "Alpha": Self.stored(ceAll: 0, cePackage: 0, caDirect: 1, caTests: 0, instability: -0.0),
            "Gamma": Self.stored(ceAll: 0, cePackage: 0, caDirect: 0, caTests: 0, instability: nil)
        ]
        let alpha = try Self.value(facts, "Alpha", "instability")
        #expect(alpha.index == 0 && alpha.agrees == false)
        #expect(try Self.value(facts, "Gamma", "instability").agrees)
    }
}
