//
//  TestCallGraph.swift
//  SwiftStatsCore
//
//  What the test targets' code refers to in the coverage build's index
//  (`CoverageIndex`), by what holds the reference: a test, a helper, or a
//  fixture (a property, whose initial value refers to what builds it).
//  Each reference is one the compiler resolved, so it names one overload,
//  whatever the test writes. Where it is, is found as the `index` collector
//  finds it (`ReferenceResolver.container(of:)`), with a function's nested
//  functions counted as the function itself. A reference in a `@Test`
//  trait (`.enabled(if: isReady())`) is left out: the trait decides whether
//  the test runs, and isn't what it tests.
//
//  A call of a protocol's requirement, or of a method a subclass
//  overrides, doesn't say which type's is run. It is kept apart with the
//  types whose values run each that might be (`Uncertain`), for the reader
//  of the graph to judge by the types the test uses.
//

/// The references test code makes, by what makes them.
struct TestCallGraph {
    /// Something that refers to other code.
    enum Node: Hashable {
        /// A function record, by key; the outermost one of nested ones.
        case record(String)
        /// A symbol that isn't a record, by USR: a stored property.
        case symbol(SpelledName)
    }

    /// One of the functions a call through a requirement, or of an
    /// overridden method, may run.
    struct Uncertain: Hashable {
        /// The function.
        let node: Node
        /// The types whose values run it: the one it is a member of, and
        /// those that inherit it; empty when the index gives none.
        let types: Set<SpelledName>
    }

    /// What one node refers to.
    struct References {
        /// The production functions, by key.
        var production: Set<String> = []
        /// The test targets' own functions and properties.
        var helpers: Set<Node> = []
        /// What its calls through requirements and of overridden methods
        /// may run, production functions and helpers.
        var uncertain: Set<Uncertain> = []
        /// The types it names, or uses a member of.
        var types: Set<SpelledName> = []
    }

    /// The kinds of symbol that are types.
    static let typeKinds: Set<Int> = [
        IndexSymbolKind.struct, IndexSymbolKind.class, IndexSymbolKind.enum, IndexSymbolKind.protocol
    ]

    /// What each node refers to.
    let references: [Node: References]
    /// The production functions the index has a symbol for, by key.
    let production: Set<String>
    /// The USRs of each of them, by key: its own, and its getter's for a
    /// shorthand subscript.
    let symbols: [String: [SpelledName]]
    /// The static and class methods of the test targets, by key.
    let typeMethods: Set<String>

    /// The graph of `snapshot`, the index of the coverage build of the
    /// package at `scan`'s root, whose test targets are `scan`'s; a test's
    /// references within its `traits` (by key) are left out.
    init(snapshot: IndexSnapshot, scan: IndexAdapter.Scan, traits: [String: [SourceSpan]]) {
        let files = Set(scan.files.map(\.path))
        let join = USRJoin(snapshot: snapshot, scan: scan, changedFiles: [])
        let input = IndexCoupling.input(snapshot: snapshot, join: join, scan: scan, joinable: files)
        var reader = Reader(input)
        var found: [Node: References] = [:]
        for located in input.facts.references {
            guard let target = input.targetOfFile[located.file], input.testModules.contains(target),
                  let node = reader.node(holding: located) else {
                continue
            }
            if case .record(let key) = node, let spans = traits[key] {
                let position = SourcePosition(line: located.occurrence.line, column: located.occurrence.column)
                if spans.contains(where: { $0.contains(position) }) {
                    continue
                }
            }
            reader.add(located.occurrence, to: &found[node, default: References()])
        }
        references = found
        production = Set(scan.records.filter { $0.role == .production && join.primary[$0.key] != nil }.map(\.key))
        symbols = Dictionary(uniqueKeysWithValues: production.map { key in
            (key, [join.primary[key], join.secondary[key]].compactMap(\.self))
        })
        let kinds = [IndexSymbolKind.staticMethod, IndexSymbolKind.classMethod]
        typeMethods = Set(
            scan.records
                .filter { $0.role != .production }
                .filter { join.primaryDefinitions[$0.key].map { kinds.contains($0.occurrence.kind) } ?? false }
                .map(\.key)
        )
    }
}
