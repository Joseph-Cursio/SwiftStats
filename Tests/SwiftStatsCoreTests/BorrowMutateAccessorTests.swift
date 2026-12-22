//
//  BorrowMutateAccessorTests.swift
//  SwiftStatsCoreTests
//
//  `borrow` and `mutate` accessors (issue 100), which Swift 6.4 compiles
//  without a flag: each is a record, in a scan and in the history, and the
//  index's symbol for it, whose raw subkind the C header doesn't name and
//  whose only relation to its property is `childOf` (as a `_read`,
//  `_modify` or `init` accessor's is), is its USR and takes its property's
//  references.
//

@testable import SwiftStatsCore
import Testing

/// `borrow` and `mutate` accessors, parsed and joined to the index.
@Suite("borrow and mutate accessors")
struct BorrowMutateAccessorTests {
    /// A property with both accessors, one function that reads it and one
    /// that writes it.
    private static let source = """
        struct Bin {
            var stored = 1
            var value: Int {
                borrow { return stored }
                mutate { return &stored }
            }
        }
        func read(_ bin: Bin) -> Int { bin.value }
        func write(_ bin: inout Bin) { bin.value = 2 }

        """
    /// The property's USR.
    private static let property: SpelledName = "s:value"
    /// The key of its `borrow` accessor.
    private static let borrowKey = "Lib::Bin::var value: Int { borrow }"
    /// The key of its `mutate` accessor.
    private static let mutateKey = "Lib::Bin::var value: Int { mutate }"
    /// The key of the function that reads it.
    private static let readerKey = "Lib::func read(_: Bin) -> Int"
    /// The key of the function that writes it.
    private static let writerKey = "Lib::func write(_: inout Bin)"

    /// What the index holds of `source`, as Swift 6.4.4 writes it: the
    /// accessors related to their property by `childOf` alone.
    private static var occurrences: [IndexOccurrenceFact] {
        let child = [USRJoinRuleTests.relation(IndexSymbolKind.RelationRole.childOf, to: property.text)]
        return [
            USRJoinRuleTests.definition(
                "s:borrow",
                at: (line: 4, column: 9),
                kind: IndexSymbolKind.instanceMethod,
                subkind: IndexSymbolKind.Subkind.swiftAccessorBorrow,
                relations: child
            ),
            USRJoinRuleTests.definition(
                "s:mutate",
                at: (line: 5, column: 9),
                kind: IndexSymbolKind.instanceMethod,
                subkind: IndexSymbolKind.Subkind.swiftAccessorMutate,
                relations: child
            ),
            function("s:read", line: 8),
            function("s:write", line: 9),
            reference(from: "s:read", line: 8, role: IndexSymbolKind.Role.read),
            reference(from: "s:write", line: 9, role: IndexSymbolKind.Role.write)
        ]
    }

    /// The definition of the free function `usr` on `line`.
    private static func function(_ usr: String, line: Int) -> IndexOccurrenceFact {
        USRJoinRuleTests.definition(
            usr,
            at: (line: line, column: 6),
            kind: IndexSymbolKind.function,
            subkind: IndexSymbolKind.Subkind.plain,
            relations: []
        )
    }

    /// A reference with `role` to the property, on `line`, contained by the
    /// function `usr`.
    private static func reference(from usr: String, line: Int, role: UInt64) -> IndexOccurrenceFact {
        IndexOccurrenceFact(
            line: line,
            column: 36,
            roles: IndexSymbolKind.Role.reference | role,
            usr: property,
            name: "value",
            kind: IndexSymbolKind.instanceProperty,
            subkind: IndexSymbolKind.Subkind.plain,
            properties: 0,
            relations: [USRJoinRuleTests.relation(IndexSymbolKind.RelationRole.containedBy, to: usr)]
        )
    }

    /// The join of `records`, `source`'s, with `occurrences`.
    private static func join(_ records: [FunctionRecord], file: String) -> USRJoin {
        let record = IndexSnapshot.Record(name: "R", path: file, occurrences: occurrences)
        return USRJoin(
            snapshot: USRJoinRuleTests.snapshot(units: [(file, ["R"])], records: [record]),
            records: records,
            files: [file],
            changedFiles: []
        )
    }

    /// The ownership `facts` give with no type records.
    private static func ownership(_ facts: OccurrenceFacts, file: String) -> TypeOwnership {
        TypeOwnership(facts: facts, records: [], fileScopedTypes: [:], testModules: [], joinable: [file])
    }

    @Test("""
        a borrow and a mutate accessor are records of their own in either order, on a property or a subscript, \
        and a member after them stays in its type
        """)
    func records() {
        let records = CollectorHarness.collect("""
            public struct Bin {
                var stored = 1
                public var first: Int {
                    mutate { if stored > 3 { stored = 0 }; return &stored }
                    borrow { return stored }
                }
                public subscript(index: Int) -> Int {
                    borrow { return stored }
                    mutate { if index > 3 { stored = 0 }; return &stored }
                }
                func after() {}
            }

            """)

        #expect(records.map(\.key) == [
            "Lib::Bin::var first: Int { mutate }",
            "Lib::Bin::var first: Int { borrow }",
            "Lib::Bin::subscript(_: Int) -> Int",
            "Lib::Bin::subscript(_: Int) -> Int / { borrow }",
            "Lib::Bin::subscript(_: Int) -> Int / { mutate }",
            "Lib::Bin::func after()"
        ])
        #expect(records.map(\.accessorKind) == ["mutate", "borrow", nil, "borrow", "mutate", nil])
        #expect(records.map(\.range.start.line) == [4, 5, 7, 8, 9, 11])
        #expect(records.allSatisfy { $0.typePath == "Bin" })
    }

    @Test("a mutate accessor takes its property's private(set) level, and a borrow accessor doesn't")
    func access() {
        let records = CollectorHarness.collect("""
            public struct Bin {
                var stored = 1
                public private(set) var value: Int {
                    borrow { return stored }
                    mutate { return &stored }
                }
            }

            """)

        #expect(records.map(\.access) == [.public, .private])
    }

    @Test("a requirement's accessors are no records, and a getter that calls a function named read has none")
    func others() {
        let keys = CollectorHarness.keys("""
            protocol Holder {
                var item: Int { borrow mutate }
            }
            func read(_ body: () -> Int) -> Int { body() }
            struct Reader {
                var value: Int { read { 3 } }
            }

            """)

        #expect(keys == ["Lib::func read(_: () -> Int) -> Int", "Lib::Reader::var value: Int { get }"])
    }

    @Test("the history gives a file's borrow and mutate accessors the scan's keys")
    func history() {
        let file = HistoryParser.parse(Self.source, path: "Sources/Lib/Bin.swift", module: "Lib", isTest: false)

        #expect(file.rows.map(\.key) == CollectorHarness.keys(Self.source))
        #expect(file.rows.map(\.key).contains(Self.mutateKey))
    }

    @Test("each accessor takes only the symbol of its own subkind")
    func subkinds() throws {
        let records = CollectorHarness.collect(Self.source)
        let subkinds = [
            "borrow": IndexSymbolKind.Subkind.swiftAccessorBorrow,
            "mutate": IndexSymbolKind.Subkind.swiftAccessorMutate,
            "get": IndexSymbolKind.Subkind.accessorGetter,
            "set": IndexSymbolKind.Subkind.accessorSetter
        ]
        for keyword in ["borrow", "mutate"] {
            let record = try #require(records.first { $0.accessorKind == keyword })
            for (other, subkind) in subkinds {
                let definition = USRJoinRuleTests.definition(
                    "s:any",
                    at: (line: 4, column: 9),
                    kind: IndexSymbolKind.instanceMethod,
                    subkind: subkind,
                    relations: []
                )
                #expect(USRKinds.isCompatible(record, with: definition) == (other == keyword), "\(keyword) \(other)")
            }
        }
    }

    @Test("""
        an accessor's owner is what its childOf or accessorOf relation names, whatever its kind, and no other \
        relation names one
        """)
    func owners() {
        typealias Role = IndexSymbolKind.RelationRole
        let owners = { (roles: UInt64) in
            USRKinds.accessorOwners(of: USRJoinRuleTests.definition(
                "s:any",
                at: (line: 1, column: 1),
                kind: IndexSymbolKind.instanceMethod,
                subkind: IndexSymbolKind.Subkind.swiftAccessorRead,
                relations: [USRJoinRuleTests.relation(roles, to: Self.property.text)]
            ))
        }

        #expect(owners(Role.childOf) == [Self.property])
        #expect(owners(Role.accessorOf) == [Self.property])
        #expect(owners(Role.childOf | Role.accessorOf) == [Self.property])
        #expect(owners(Role.overrideOf).isEmpty)
    }

    @Test("""
        each accessor gets its USR; a read of the property counts for its borrow accessor and a write for its \
        mutate accessor, and dead code finds both by the property
        """)
    func references() throws {
        let records = CollectorHarness.collect(Self.source)
        let file = try #require(records.first?.file)
        let join = Self.join(records, file: file)
        let facts = OccurrenceFacts(occurrences: [file: Self.occurrences], targets: [file: "Lib"], joinable: [file])
        let ownership = Self.ownership(facts, file: file)
        let graph = ReferenceGraph(ReferenceGraph.Input(
            join: join,
            records: records,
            facts: facts,
            ownership: ownership,
            topLevelLines: [:],
            testModules: [],
            targetOfFile: [file: "Lib"]
        ))

        #expect(join.primary == [
            Self.borrowKey: "s:borrow", Self.mutateKey: "s:mutate", Self.readerKey: "s:read",
            Self.writerKey: "s:write"
        ])
        #expect(join.withoutRecord.isEmpty)
        #expect(graph.referrers[Self.borrowKey]?.sameModule == [.record(Self.readerKey)])
        #expect(graph.referrers[Self.mutateKey]?.sameModule == [.record(Self.writerKey)])
        let dead = DeadCodeIndex(join: join, records: records, ownership: ownership)
        #expect(dead.accessorsByProperty == [Self.property: [Self.borrowKey, Self.mutateKey]])
    }
}
