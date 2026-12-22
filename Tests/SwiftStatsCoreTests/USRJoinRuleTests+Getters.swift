//
//  USRJoinRuleTests+Getters.swift
//  SwiftStatsCoreTests
//
//  A shorthand subscript's getters (M7, design §3.3): the earliest getter
//  whose `accessorOf` relation names the subscript's USR becomes its
//  secondary accessor USR, when the subscript has no accessor records of
//  its own; every other getter, and a getter naming another USR, is listed
//  as an incompatible kind; a setter never becomes one. And the order
//  definitions with no record are listed in: by file and position, a
//  getter set aside last included.
//

@testable import SwiftStatsCore
import Testing

/// A subscript's getters, and the order of definitions with no record.
extension USRJoinRuleTests {
    /// The shorthand subscript every getter here lies in.
    static let subscriptKey = "Lib::subscript(_: Int) -> Int"
    /// Its USR.
    static let subscriptUSR = "s:sub"
    /// The line it starts on, its own definition and its getters there.
    static let subscriptLine = 2
    /// The column it starts at, its own definition there.
    static let subscriptColumn = 5
    /// The column of its closing brace.
    static let subscriptEndColumn = 6

    /// The subscript's own definition, at its start.
    static var subscriptDefinition: IndexOccurrenceFact {
        definition(
            subscriptUSR,
            at: (line: subscriptLine, column: subscriptColumn),
            kind: IndexSymbolKind.instanceProperty,
            subkind: IndexSymbolKind.Subkind.swiftSubscript,
            relations: []
        )
    }

    /// The subscript's record, from its start to its closing brace on
    /// `lastLine`.
    static func subscriptRecord(through lastLine: Int) -> FunctionRecord {
        record(
            subscriptKey,
            kind: .subscriptDeclaration,
            range: SourceSpan(
                start: SourcePosition(line: subscriptLine, column: subscriptColumn),
                end: SourcePosition(line: lastLine, column: subscriptEndColumn)
            ),
            accessor: nil
        )
    }

    /// An accessor definition of `usr` of `subkind` at column `column` of
    /// the subscript's first line, inside its record, related as
    /// `relations` say.
    static func accessor(
        _ usr: String,
        subkind: Int,
        column: Int,
        relations: [IndexOccurrenceFact.Relation]
    ) -> IndexOccurrenceFact {
        definition(
            usr,
            at: (line: subscriptLine, column: column),
            kind: IndexSymbolKind.instanceMethod,
            subkind: subkind,
            relations: relations
        )
    }

    @Test("""
        a getter whose accessorOf relation names another USR is no secondary, though another relation names the \
        subscript: it is listed as an incompatible kind, before a later definition outside every record
        """)
    func getterOfAnotherSymbol() {
        let getter = Self.accessor(
            "s:get",
            subkind: IndexSymbolKind.Subkind.accessorGetter,
            column: 40,
            relations: [
                Self.relation(IndexSymbolKind.RelationRole.accessorOf, to: "s:other"),
                Self.relation(IndexSymbolKind.RelationRole.childOf, to: Self.subscriptUSR)
            ]
        )
        let free = Self.definition(
            "s:free",
            at: (line: 9, column: 1),
            kind: IndexSymbolKind.function,
            subkind: IndexSymbolKind.Subkind.plain,
            relations: []
        )

        let join = USRJoin(
            snapshot: Self.snapshot([Self.subscriptDefinition, getter, free]),
            records: [Self.subscriptRecord(through: 4)],
            files: [Self.file],
            changedFiles: []
        )

        #expect(join.primary == [Self.subscriptKey: SpelledName(Self.subscriptUSR)])
        #expect(join.secondary.isEmpty)
        #expect(Self.shown(join.withoutRecord) == [
            "noRecord s:get \(Self.subscriptKey) incompatibleKind", "noRecord s:free - outsideRecords"
        ])
    }

    @Test("""
        of two getters naming the subscript, the earlier in source order is its secondary and the other is listed; \
        a subscript with an accessor record of its own takes no getter, nor does any subscript take a setter
        """)
    func gettersAndSetters() {
        let names = [Self.relation(IndexSymbolKind.RelationRole.accessorOf, to: Self.subscriptUSR)]
        let getter = IndexSymbolKind.Subkind.accessorGetter
        let explicitGet = Self.record(
            Self.subscriptKey + " / { get }",
            kind: .accessor,
            range: Self.span((3, 9), (3, 30)),
            accessor: Accessor(name: "subscript", keyword: "get", parent: Self.subscriptKey)
        )
        let later = Self.accessor("s:getB", subkind: getter, column: 40, relations: names)
        let earlier = Self.accessor("s:getA", subkind: getter, column: 30, relations: names)
        let setter = Self.accessor(
            "s:set",
            subkind: IndexSymbolKind.Subkind.accessorSetter,
            column: 40,
            relations: names
        )

        let two = USRJoin(
            snapshot: Self.snapshot([Self.subscriptDefinition, later, earlier]),
            records: [Self.subscriptRecord(through: 4)],
            files: [Self.file],
            changedFiles: []
        )
        let withAccessors = USRJoin(
            snapshot: Self.snapshot([Self.subscriptDefinition, earlier]),
            records: [Self.subscriptRecord(through: 6), explicitGet],
            files: [Self.file],
            changedFiles: []
        )
        let withSetter = USRJoin(
            snapshot: Self.snapshot([Self.subscriptDefinition, setter]),
            records: [Self.subscriptRecord(through: 4)],
            files: [Self.file],
            changedFiles: []
        )

        #expect(two.secondary == [Self.subscriptKey: "s:getA"])
        #expect(Self.shown(two.withoutRecord) == ["noRecord s:getB \(Self.subscriptKey) incompatibleKind"])
        #expect(withAccessors.secondary.isEmpty)
        #expect(Self.shown(withAccessors.withoutRecord) == ["noRecord s:getA \(Self.subscriptKey) incompatibleKind"])
        #expect(withSetter.secondary.isEmpty)
        #expect(Self.shown(withSetter.withoutRecord) == ["noRecord s:set \(Self.subscriptKey) incompatibleKind"])
    }
}
