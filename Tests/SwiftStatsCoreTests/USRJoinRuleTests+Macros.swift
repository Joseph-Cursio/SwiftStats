//
//  USRJoinRuleTests+Macros.swift
//  SwiftStatsCoreTests
//
//  The USR join around macros (issue 146): the observers `@Observable` moves
//  to a property of its own, put back where they are written, and the
//  definitions in a freestanding macro's arguments, which go to no record.
//  The records are a measured package's, the index occurrences written by
//  hand as the compiler gives them.
//

@testable import SwiftStatsCore
import Testing

extension USRJoinRuleTests {
    /// The column a member property's name is at.
    private static let propertyColumn = 9

    /// `source` as `file` of a package, measured, and joined with
    /// `occurrences`.
    private static func join(_ source: String, _ occurrences: [IndexOccurrenceFact]) throws -> USRJoin {
        let package = try TemporaryPackage([file: source])
        defer { package.remove() }
        let measured = PackageScanner.measure(
            TargetResolver.resolve(try package.describer.describePackage(at: package.root)),
            root: package.root,
            configuration: SwiftStatsConfiguration()
        )
        return USRJoin(
            snapshot: snapshot(
                units: [(path: file, records: ["R"])],
                records: [IndexSnapshot.Record(name: "R", path: file, occurrences: occurrences)]
            ),
            records: measured.records,
            files: [file],
            changedFiles: [],
            macroArguments: measured.macroArguments
        )
    }

    /// A definition of the property `name`, whose USR is `usr`, of the type
    /// `type`, at `line`, implicit when `isImplicit`.
    private static func property(
        _ name: String,
        usr: String,
        of type: String,
        at line: Int,
        isImplicit: Bool
    ) -> IndexOccurrenceFact {
        IndexOccurrenceFact(
            line: line,
            column: propertyColumn,
            roles: IndexSymbolKind.Role.definition | (isImplicit ? IndexSymbolKind.Role.implicit : 0),
            usr: SpelledName(usr),
            name: name,
            kind: IndexSymbolKind.instanceProperty,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0,
            relations: [relation(IndexSymbolKind.RelationRole.childOf, to: type)]
        )
    }

    /// The implicit definition of the property `twin`'s observer of
    /// `subkind`, whose USR is `usr`, at the macro's attribute on `line`.
    private static func movedObserver(
        _ usr: String,
        subkind: Int,
        of twin: String,
        at line: Int
    ) -> IndexOccurrenceFact {
        let roles = IndexSymbolKind.RelationRole.childOf | IndexSymbolKind.RelationRole.accessorOf
        return IndexOccurrenceFact(
            line: line,
            column: 1,
            roles: IndexSymbolKind.Role.definition | IndexSymbolKind.Role.implicit,
            usr: SpelledName(usr),
            name: usr,
            kind: IndexSymbolKind.instanceMethod,
            subkind: subkind,
            properties: 0,
            relations: [relation(roles, to: twin)]
        )
    }

    /// `method`, as a free function when it is `name`.
    private static func asFunction(_ method: IndexOccurrenceFact, named name: String) -> IndexOccurrenceFact {
        method.name == name
            ? definition(
                name,
                at: (line: method.line, column: method.column),
                kind: IndexSymbolKind.function,
                subkind: IndexSymbolKind.Subkind.plain,
                relations: []
            )
            : method
    }

    @Test("an observer @Observable moved is the USR of the one written on the property of its own type")
    func movedObservers() throws {
        let source = """
            @Observable class Till {
                var coins = 0 {
                    willSet { }
                    didSet { }
                }
            }
            @Observable class Safe {
                var coins = 0 {
                    didSet { }
                }
            }

            """
        let didSet = IndexSymbolKind.Subkind.swiftAccessorDidSet
        let join = try Self.join(source, [
            Self.property("_coins", usr: "till._coins", of: "Till", at: 1, isImplicit: true),
            Self.property("coins", usr: "till.coins", of: "Till", at: 2, isImplicit: false),
            Self.movedObserver("till.didSet", subkind: didSet, of: "till._coins", at: 1),
            Self.movedObserver(
                "till.willSet",
                subkind: IndexSymbolKind.Subkind.swiftAccessorWillSet,
                of: "till._coins",
                at: 1
            ),
            Self.property("_coins", usr: "safe._coins", of: "Safe", at: 7, isImplicit: true),
            Self.property("coins", usr: "safe.coins", of: "Safe", at: 8, isImplicit: false),
            Self.movedObserver("safe.didSet", subkind: didSet, of: "safe._coins", at: 7)
        ])
        let safeKey = "Lib::Safe::var coins { didSet }"
        #expect(join.primary.mapValues(\.text) == [
            "Lib::Till::var coins { willSet }": "till.willSet",
            "Lib::Till::var coins { didSet }": "till.didSet",
            safeKey: "safe.didSet"
        ])
        #expect(join.primaryDefinitions[safeKey]?.occurrence.relations.map(\.usr.text) == ["safe.coins"])
        #expect(join.disagreements.isEmpty)
        #expect(join.withoutRecord.isEmpty)
    }

    @Test("a moved observer isn't a local variable's of the property's name, nor that of a name of other bytes")
    func namesakesOfMovedObservers() throws {
        let names = [SpelledFacts.composed, SpelledFacts.decomposed]
        let source = """
            @Observable class Till {
                var coins: Int = {
                    var coins = 0 { didSet { } }
                    return coins
                }() {
                    didSet { }
                }
                var \(names[0]) = 0 {
                    didSet { }
                }
                var \(names[1]) = 0 {
                    willSet { }
                }
            }

            """
        let didSet = IndexSymbolKind.Subkind.swiftAccessorDidSet
        let willSet = IndexSymbolKind.Subkind.swiftAccessorWillSet
        let join = try Self.join(source, [
            Self.property("_coins", usr: "_coins", of: "Till", at: 1, isImplicit: true),
            Self.property("coins", usr: "coins", of: "Till", at: 2, isImplicit: false),
            Self.movedObserver("coins.didSet", subkind: didSet, of: "_coins", at: 1),
            Self.property("_" + names[0], usr: "_first", of: "Till", at: 1, isImplicit: true),
            Self.property(names[0], usr: "first", of: "Till", at: 8, isImplicit: false),
            Self.movedObserver("first.didSet", subkind: didSet, of: "_first", at: 1),
            Self.property("_" + names[1], usr: "_second", of: "Till", at: 1, isImplicit: true),
            Self.property(names[1], usr: "second", of: "Till", at: 11, isImplicit: false),
            Self.movedObserver("second.willSet", subkind: willSet, of: "_second", at: 1)
        ])
        let starts = join.primaryDefinitions.values.map { "\($0.occurrence.usr.text) \($0.position.line)" }.sorted()
        #expect(starts == ["coins.didSet 6", "first.didSet 9", "second.willSet 12"])
        let owners = join.primaryDefinitions.values.flatMap(\.occurrence.relations).map(\.usr.text).sorted()
        #expect(owners == ["coins", "first", "second"])
    }

    @Test("an implicit observer whose property isn't a written one's twin is left alone")
    func otherImplicitObserver() throws {
        let source = """
            class Till {
                var coins = 0 {
                    didSet { }
                }
            }

            """
        let join = try Self.join(source, [
            Self.property("shadow", usr: "till.shadow", of: "Till", at: 1, isImplicit: true),
            Self.property("coins", usr: "till.coins", of: "Till", at: 2, isImplicit: false),
            Self.movedObserver(
                "till.didSet",
                subkind: IndexSymbolKind.Subkind.swiftAccessorDidSet,
                of: "till.shadow",
                at: 1
            )
        ])
        #expect(join.primary.isEmpty)
        #expect(join.implicitCount == 1)
    }

    @Test("a method of a type in a macro's closure goes to no record, not to the function around the macro")
    func macroArguments() throws {
        let source = """
            func exits() {
                #expect(processExitsWith: .success) {
                    struct Stub { func go() { } }
                }
                struct Box { func open() { } }
            }

            """
        let join = try Self.join(source, [
            Self.method("exits", at: (line: 1, column: 6)),
            Self.method("go", at: (line: 3, column: 28)),
            Self.method("open", at: (line: 5, column: 23))
        ].map { Self.asFunction($0, named: "exits") })
        #expect(join.primary.mapValues(\.text) == [
            "Lib::func exits()": "exits",
            "Lib::func exits() / Box::func open()": "open"
        ])
        #expect(join.disagreements.isEmpty)
        #expect(join.withoutRecord.map(\.usr) == ["go"])
        #expect(join.withoutRecord.map(\.subreason) == [.outsideRecords])
    }
}
