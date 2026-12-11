//
//  SyntaxCouplingStoreTests+Damage.swift
//  SwiftStatsCoreTests
//
//  Damaged v7 rows (M7b, design §7.2): an enum column holding no known
//  raw value, a JSON column that doesn't read, a group of function
//  columns partly null, a count that isn't its list's length, ordinals
//  that don't run from 0, or an edge naming an ordinal no type holds, each
//  read as `StoreError.damagedCoupling` with its reason, never a decoding
//  error.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingStoreTests {
    /// One way to damage the rows, and the reason the store gives.
    struct Damage: CustomTestStringConvertible, Sendable {
        /// What is damaged.
        let testDescription: String
        /// The statement doing it, to the store's one snapshot.
        let statement: String
        /// The reason given.
        let reason: String
        /// Whether only the function rows are damaged, which reading the
        /// syntax tables alone doesn't see.
        var functionRows = false
    }

    /// Damage to the syntax tables.
    static let tableDamage = [
        Damage(
            testDescription: "a syntax type's kind",
            statement: "UPDATE syntaxType SET kind = 'blob' WHERE ordinal = 0",
            reason: "a column holds `blob`, which doesn't read"
        ),
        Damage(
            testDescription: "a syntax type's kind class",
            statement: "UPDATE syntaxType SET kindClass = 'other' WHERE ordinal = 0",
            reason: "a column holds `other`, which doesn't read"
        ),
        Damage(
            testDescription: "a null reason",
            statement: "UPDATE syntaxType SET lcom4NullReason = 'why' WHERE lcom4NullReason IS NOT NULL",
            reason: "a column holds `why`, which doesn't read"
        ),
        Damage(
            testDescription: "the unresolved names",
            statement: "UPDATE syntaxType SET unresolvedTypeRefs = '{}' WHERE ordinal = 0",
            reason: "a column holds `{}`, which doesn't read"
        ),
        Damage(
            testDescription: "an edge's target class",
            statement: "UPDATE syntaxTypeEdge SET targetClass = 'odd'",
            reason: "a column holds `odd`, which doesn't read"
        ),
        Damage(
            testDescription: "an edge's kinds that aren't JSON",
            statement: "UPDATE syntaxTypeEdge SET kinds = 'not json'",
            reason: "a column holds `not json`, which doesn't read"
        ),
        Damage(
            testDescription: "an edge kind no edge has",
            statement: "UPDATE syntaxTypeEdge SET kinds = '[\"sideways\"]'",
            reason: "a column holds `sideways`, which doesn't read"
        ),
        Damage(
            testDescription: "an import pair's conditions",
            statement: "UPDATE syntaxModuleEdge SET conditions = '[1]'",
            reason: "a column holds `[1]`, which doesn't read"
        ),
        Damage(
            testDescription: "an edge naming an ordinal no type holds",
            statement: """
                UPDATE syntaxTypeEdge SET fromOrdinal = 98, toOrdinal = 99
                WHERE rowid = (SELECT min(rowid) FROM syntaxTypeEdge)
                """,
            reason: "the edge 98 → 99 names an ordinal no type holds"
        ),
        Damage(
            testDescription: "ordinals that don't run from 0",
            statement: "UPDATE syntaxType SET ordinal = 7 WHERE ordinal = 0",
            reason: "the syntax types' ordinals don't run from 0"
        )
    ]

    /// Damage to the function rows' coupling columns.
    static let functionDamage = [
        Damage(
            testDescription: "a coupling status",
            statement: "UPDATE function SET couplingStatus = 'odd' WHERE couplingStatus IS NOT NULL",
            reason: "couplingStatus `odd`",
            functionRows: true
        ),
        Damage(
            testDescription: "a fan-out group partly null",
            statement: "UPDATE function SET fanOut = NULL WHERE couplingStatus = 'computed'",
            reason: "the group of fanOut is partly null",
            functionRows: true
        ),
        Damage(
            testDescription: "a parameter group partly null",
            statement: "UPDATE function SET defaultedParameters = NULL WHERE defaultedParameters IS NOT NULL",
            reason: "the group of defaultedParameters is partly null",
            functionRows: true
        ),
        Damage(
            testDescription: "shared-state names that don't read",
            statement: "UPDATE function SET commonCouplingNames = 'nope' WHERE commonCouplingNames IS NOT NULL",
            reason: "commonCouplingNames `nope` doesn't read",
            functionRows: true
        ),
        Damage(
            testDescription: "shared-state names gone, their counts kept",
            statement: "UPDATE function SET commonCouplingNames = NULL",
            reason: "the shared-state columns are partly null",
            functionRows: true
        ),
        Damage(
            testDescription: "a shared-state count that isn't its list's length",
            statement: "UPDATE function SET globalRefs = globalRefs + 1 WHERE globalRefs IS NOT NULL",
            reason: "a shared-state count isn't its list's length",
            functionRows: true
        )
    ]

    /// Checks that `call` throws the damaged-coupling error `damage` gives
    /// for snapshot `id`.
    private static func expectDamaged(_ damage: Damage, id: Int64, _ call: () throws -> Void) {
        do {
            try call()
            Issue.record("\(damage.testDescription) read back")
        } catch let StoreError.damagedCoupling(snapshot, reason) {
            #expect(snapshot == id)
            #expect(reason == damage.reason)
        } catch {
            Issue.record("\(damage.testDescription) threw \(error)")
        }
    }

    @Test("damaged coupling rows read as damaged coupling, with their reason", arguments: tableDamage + functionDamage)
    func damaged(_ damage: Damage) throws {
        let made = try TemporaryStore("SyntaxCouplingStore")
        defer { made.remove() }
        let stored = try SnapshotHarness.stored(Self.shapes, commit: "c1", in: made.store)
        let coupling = try #require(stored.syntaxCoupling)
        #expect(coupling.types.count == 3 && coupling.edges.count == 2 && coupling.moduleEdges.count == 1)
        #expect(coupling.types.contains { $0.lcom4NullReason != nil })
        #expect(stored.functions.contains { $0.coupling?.common?.globals == ["limit"] })

        try SnapshotHarness.sqlite(made.url, damage.statement)

        Self.expectDamaged(damage, id: stored.id) {
            _ = try made.store.load(id: stored.id)
        }
        if damage.functionRows {
            #expect(try made.store.syntaxCoupling(id: stored.id) == coupling)
        } else {
            Self.expectDamaged(damage, id: stored.id) {
                _ = try made.store.syntaxCoupling(id: stored.id)
            }
        }
    }

    @Test("the damaged-coupling error says which snapshot and why, and to rescan")
    func damagedDescription() {
        let error = StoreError.damagedCoupling(snapshot: 3, reason: "couplingStatus `odd`")

        #expect(error.description == """
            the coupling rows of snapshot 3 are damaged (couplingStatus `odd`); rescan its commit to rebuild them
            """)
    }
}
