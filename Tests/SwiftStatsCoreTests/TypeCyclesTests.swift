@testable import SwiftStatsCore
import Testing

/// USR type cycles over synthetic graphs (M7, design §4.3): Tarjan's
/// strongly connected components of two or more types, numbered the
/// largest first, then by first member, whatever order the walk finds
/// them in.
@Suite("Type cycles")
struct TypeCyclesTests {
    /// A type in module `M` whose path is its name.
    private static func identity(_ name: SpelledName) -> TypeIdentity {
        TypeIdentity(module: "M", typePath: name.text, typeFile: "")
    }

    @Test("""
        components of two or more types are cycles, numbered the largest first, then by first member; a self \
        edge, a chain and a lone type are none
        """)
    func numbering() {
        let edges: [SpelledName: Set<SpelledName>] = [
            "E": ["F"], "F": ["E"],
            "A": ["B"], "B": ["C"], "C": ["A", "D"],
            "Y": ["Z"], "Z": ["Y"],
            "S": ["S"], "P": ["Q"], "Q": ["R"]
        ]
        let nodes: [SpelledName] = ["A", "B", "C", "D", "E", "F", "P", "Q", "R", "S", "Y", "Z", "L"]
        let cycles = TypeCycles(nodes: nodes.reversed(), edges: edges, identity: Self.identity)
        #expect(cycles.cycles == [["A", "B", "C"], ["E", "F"], ["Y", "Z"]])
        #expect(cycles.numbers == ["A": 1, "B": 1, "C": 1, "E": 2, "F": 2, "Y": 3, "Z": 3])
    }

    @Test("""
        a larger cycle numbers before a smaller one whose first member comes earlier, and two cycles of one size \
        number by first member though Tarjan's walk finishes the later one first
        """)
    func numberingAgainstTheWalk() {
        let edges: [SpelledName: Set<SpelledName>] = [
            "A": ["B"], "B": ["A", "C"],
            "C": ["D"], "D": ["C"],
            "E": ["F"], "F": ["G"], "G": ["E"]
        ]
        let cycles = TypeCycles(nodes: ["A", "B", "C", "D", "E", "F", "G"], edges: edges, identity: Self.identity)
        #expect(TypeCycles.components([[1], [0, 2], [3], [2]]) == [[3, 2], [1, 0]])
        #expect(cycles.cycles == [["E", "F", "G"], ["A", "B"], ["C", "D"]])
        #expect(cycles.numbers == ["A": 2, "B": 2, "C": 3, "D": 3, "E": 1, "F": 1, "G": 1])
    }

    @Test("members are ordered by identity, so a file-scoped type sorts by its file after the plain one")
    func identityOrder() {
        let identities: [SpelledName: TypeIdentity] = [
            "u1": TypeIdentity(module: "M", typePath: "Book", typeFile: "b.swift"),
            "u2": TypeIdentity(module: "M", typePath: "Book", typeFile: ""),
            "u3": TypeIdentity(module: "L", typePath: "Zed", typeFile: "")
        ]
        let cycles = TypeCycles(
            nodes: ["u1", "u2", "u3"],
            edges: ["u1": ["u2"], "u2": ["u3"], "u3": ["u1"]]
        ) { identities[$0] ?? .unknown }
        #expect(cycles.cycles == [["u3", "u2", "u1"]])
    }

    @Test("two types whose USRs differ only in Unicode form, each naming the other, are a cycle of two")
    func spelledUSRs() {
        let usrs = [SpelledName(SpelledFacts.decomposed), SpelledName(SpelledFacts.composed)]
        let edges: [SpelledName: Set<SpelledName>] = [usrs[0]: [usrs[1]], usrs[1]: [usrs[0]]]

        for nodes in [usrs, usrs.reversed()] {
            let cycles = TypeCycles(nodes: nodes, edges: edges, identity: Self.identity)

            #expect(cycles.cycles.map { Set($0) } == [Set(usrs)])
            #expect(cycles.numbers == [usrs[0]: 1, usrs[1]: 1])
        }
        #expect(TypeCycles(nodes: usrs, edges: [usrs[0]: [usrs[1]]], identity: Self.identity).cycles.isEmpty)
    }

    @Test("""
        an edge into a component already found, a cycle or a lone type finished earlier, joins nothing to it: \
        the later cycle is still found and numbered
        """)
    func crossEdges() {
        let edges: [SpelledName: Set<SpelledName>] = [
            "A": ["B"], "B": ["A"],
            "C": ["A", "D"], "D": ["C"],
            "E": ["L"], "L": [],
            "F": ["L", "G"], "G": ["F", "E"]
        ]
        let cycles = TypeCycles(nodes: ["A", "B", "C", "D", "E", "F", "G", "L"], edges: edges, identity: Self.identity)
        #expect(cycles.cycles == [["A", "B"], ["C", "D"], ["F", "G"]])
        #expect(cycles.numbers == ["A": 1, "B": 1, "C": 2, "D": 2, "F": 3, "G": 3])
    }

    @Test("a chain of ten thousand types, ending in a two-type cycle, is searched without deep recursion")
    func deepChain() {
        let count = 10_000
        let names = (0 ..< count).map { SpelledName("T\($0)") }
        var edges: [SpelledName: Set<SpelledName>] = [:]
        for (index, name) in names.enumerated().dropLast() {
            edges[name] = [names[index + 1]]
        }
        edges[names[count - 1]] = [names[count - 2]]
        let cycles = TypeCycles(nodes: names, edges: edges, identity: Self.identity)
        #expect(cycles.cycles == [[names[count - 2], names[count - 1]]])
        #expect(cycles.numbers.count == 2)
    }

    @Test("a cycle through ten thousand types is found without deep recursion")
    func deepCycle() {
        let count = 10_000
        let names = (0 ..< count).map { SpelledName("T\($0)") }
        var edges: [SpelledName: Set<SpelledName>] = [:]
        for (index, name) in names.enumerated() {
            edges[name] = [names[(index + 1) % count]]
        }
        let cycles = TypeCycles(nodes: names, edges: edges, identity: Self.identity)
        #expect(cycles.cycles.count == 1 && cycles.cycles.first?.count == count)
        #expect(cycles.numbers.count == count)
    }
}
