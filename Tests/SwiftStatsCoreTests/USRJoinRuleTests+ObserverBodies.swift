//
//  USRJoinRuleTests+ObserverBodies.swift
//  SwiftStatsCoreTests
//
//  The USR join of what is written in a function (issue 146): the functions
//  in an observer `@Observable` moved, put back where they are written, and
//  the requirements of a protocol declared in a function, which go to no
//  record. The occurrences are as the compiler gives them.
//

@testable import SwiftStatsCore
import Testing

extension USRJoinRuleTests {
    /// The key of the observer every function here is in.
    private static let observer = "Lib::Till::var coins { didSet }"
    /// The line its property is on.
    private static let coinsLine = 2
    /// What parts it from the rest of their keys.
    private static let separator = " / "

    /// The relation of a requirement to its protocol, `Shape`.
    private static var shape: IndexOccurrenceFact.Relation {
        IndexOccurrenceFact.Relation(
            roles: IndexSymbolKind.RelationRole.childOf,
            usr: SpelledName("Shape"),
            name: "Shape",
            kind: IndexSymbolKind.protocol,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0
        )
    }

    /// A definition of the function `usr`, as the index has a local one.
    private static func function(
        _ usr: String,
        at place: (line: Int, column: Int),
        relations: [IndexOccurrenceFact.Relation]
    ) -> IndexOccurrenceFact {
        definition(
            usr,
            at: place,
            kind: IndexSymbolKind.function,
            subkind: IndexSymbolKind.Subkind.plain,
            relations: relations
        )
    }

    /// The implicit definition of `name`, whose USR is `usr`, at the macro's
    /// attribute: a function, or what `kind` and `subkind` say, declared in
    /// the symbol `parent`, or an accessor of it.
    private static func moved(
        _ name: String,
        usr: String,
        in parent: String,
        kind: Int = IndexSymbolKind.function,
        subkind: Int = IndexSymbolKind.Subkind.plain
    ) -> IndexOccurrenceFact {
        let accessors = [IndexSymbolKind.Subkind.accessorGetter, IndexSymbolKind.Subkind.accessorSetter]
        let accessor = accessors.contains(subkind) ? IndexSymbolKind.RelationRole.accessorOf : 0
        return IndexOccurrenceFact(
            line: 1,
            column: 1,
            roles: IndexSymbolKind.Role.definition | IndexSymbolKind.Role.implicit,
            usr: SpelledName(usr),
            name: name,
            kind: kind,
            subkind: subkind,
            properties: IndexSymbolKind.Property.local,
            relations: [relation(IndexSymbolKind.RelationRole.childOf | accessor, to: parent)]
        )
    }

    /// The USRs, by key without the observer's, of the functions in a moved
    /// `didSet` that holds `body`, whose definitions are `definitions`.
    private static func usrs(in body: String, _ definitions: [IndexOccurrenceFact]) throws -> [String: String] {
        let source = """
            @Observable class Till {
                var coins = 0 {
                    didSet {
                        \(body)
                    }
                }
            }

            """
        let join = try join(source, [
            property("_coins", usr: "_coins", of: "Till", at: 1, isImplicit: true),
            property("coins", usr: "coins", of: "Till", at: coinsLine, isImplicit: false),
            movedObserver("didSet", subkind: IndexSymbolKind.Subkind.swiftAccessorDidSet, of: "_coins", at: 1)
        ] + definitions)
        #expect(join.primary[observer]?.text == "didSet")
        #expect(join.disagreements.isEmpty)
        #expect(join.withoutRecord.isEmpty)
        let inside = join.primary.filter { $0.key != observer }
        return Dictionary(uniqueKeysWithValues: inside.map { key, usr in
            (String(key.dropFirst(observer.count + separator.count)), usr.text)
        })
    }

    @Test("a function in a moved observer is the USR declared in the same function, of its name, kind and labels")
    func functionsInMovedObserver() throws {
        let body = """
            func add(_ one: Int) { func add(_ one: Int) { } }
            func add(`in` one: Int) { }
            func add() { }
            var twice: Int { 2 }
            """
        let found = try Self.usrs(in: body, [
            Self.moved("add(_:)", usr: "inner", in: "outer"),
            Self.moved("add(_:)", usr: "outer", in: "didSet"),
            Self.moved("add(in:)", usr: "labelled", in: "didSet"),
            Self.moved("add()", usr: "none", in: "didSet"),
            Self.moved("twice", usr: "twice", in: "didSet", kind: IndexSymbolKind.variable),
            Self.moved("getter:twice", usr: "getter", in: "twice", subkind: IndexSymbolKind.Subkind.accessorGetter),
            Self.moved("add(_:)", usr: "elsewhere", in: "another")
        ])
        #expect(found == [
            "func add(_: Int)": "outer",
            "func add(_: Int) / func add(_: Int)": "inner",
            "func add(`in`: Int)": "labelled",
            "func add()": "none",
            "var twice: Int { get }": "getter"
        ])
    }

    @Test("a member of a local type in a moved observer is the USR under the types of the same names")
    func membersInMovedObserver() throws {
        let body = """
            struct Out { struct `In.side` { init() { }; subscript(row: Int) -> Int { get { 1 } set { } } } }
            struct Side { init() { }; var last: Int = { struct Deep { init() { } }; return 1 }() }
            """
        let row = "Out.`In.side`::subscript(_: Int) -> Int"
        let getter = IndexSymbolKind.Subkind.accessorGetter
        let setter = IndexSymbolKind.Subkind.accessorSetter
        let method = IndexSymbolKind.instanceMethod
        let found = try Self.usrs(in: body, [
            Self.moved("Out", usr: "Out", in: "didSet", kind: IndexSymbolKind.struct),
            Self.moved("In.side", usr: "In", in: "Out", kind: IndexSymbolKind.struct),
            Self.moved("Side", usr: "Side", in: "didSet", kind: IndexSymbolKind.struct),
            Self.moved("init()", usr: "In.init", in: "In", kind: IndexSymbolKind.constructor),
            Self.moved("init()", usr: "Side.init", in: "Side", kind: IndexSymbolKind.constructor),
            Self.moved("Deep", usr: "Deep", in: "Side", kind: IndexSymbolKind.struct),
            Self.moved("init()", usr: "Deep.init", in: "Deep", kind: IndexSymbolKind.constructor),
            Self.moved(
                "subscript(_:)",
                usr: "row",
                in: "In",
                kind: IndexSymbolKind.instanceProperty,
                subkind: IndexSymbolKind.Subkind.swiftSubscript
            ),
            Self.moved("getter:subscript(_:)", usr: "row.get", in: "row", kind: method, subkind: getter),
            Self.moved("setter:subscript(_:)", usr: "row.set", in: "row", kind: method, subkind: setter)
        ])
        #expect(found == [
            "Out.`In.side`::init()": "In.init",
            "Side::init()": "Side.init",
            "Side::var last: Int = <initializer> / Deep::init()": "Deep.init",
            row: "row",
            row + " / { get }": "row.get",
            row + " / { set }": "row.set"
        ])
    }

    @Test("of functions in a moved observer that the index doesn't tell apart, none has a USR, nor what is in them")
    func likeFunctionsInMovedObserver() throws {
        let body = """
            func add(_ one: Int) { func only() { } }
            func add(_ one: String) { }
            func lone() { }
            #if os(Linux)
            func either(_ one: Int) { }
            #endif
            func either(_ one: String) { }
            """
        let found = try Self.usrs(in: body, [
            Self.moved("add(_:)", usr: "int", in: "didSet"),
            Self.moved("add(_:)", usr: "string", in: "didSet"),
            Self.moved("only()", usr: "only", in: "int"),
            Self.moved("lone()", usr: "lone.first", in: "didSet"),
            Self.moved("lone()", usr: "lone.second", in: "didSet"),
            Self.moved("either(_:)", usr: "string.only", in: "didSet")
        ])
        #expect(found.isEmpty)
    }

    @Test("a requirement of a protocol in a function goes to no record; a method of a type beside it has its own")
    func protocolInFunction() throws {
        let source = """
            func outer() {
                protocol Shape { func area(); var side: Int { get } }
                struct Square { func area() { } }
            }

            """
        let join = try Self.join(source, [
            Self.function("outer", at: (line: 1, column: 6), relations: []),
            Self.function("Shape.area", at: (line: 2, column: 27), relations: [Self.shape]),
            Self.definition(
                "Shape.side",
                at: (line: 2, column: 39),
                kind: IndexSymbolKind.instanceProperty,
                subkind: IndexSymbolKind.Subkind.plain,
                relations: [Self.shape]
            ),
            Self.definition(
                "Shape.side.get",
                at: (line: 2, column: 51),
                kind: IndexSymbolKind.instanceMethod,
                subkind: IndexSymbolKind.Subkind.accessorGetter,
                relations: [Self.relation(IndexSymbolKind.RelationRole.accessorOf, to: "Shape.side")]
            ),
            Self.method("Square.area", at: (line: 3, column: 26))
        ])
        #expect(join.primary.mapValues(\.text) == [
            "Lib::func outer()": "outer",
            "Lib::func outer() / Square::func area()": "Square.area"
        ])
        #expect(join.disagreements.isEmpty)
        #expect(Self.shown(join.withoutRecord) == [
            "noRecord Shape.area - requirement", "noRecord Shape.side.get - requirement"
        ])
    }
}
