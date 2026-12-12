//
//  SyntaxDraftCohesionClauseTests.swift
//  SwiftStatsCoreTests
//
//  The self-test of `SyntaxDraftModel`'s LCOM4 clause (M7b PBT round 2,
//  R2.3's per-type postconditions): exactly one of LCOM4 and a null reason
//  is set, the reasons are design §2.3's four in its order, an enum's, a
//  protocol's or a group's reason is `not_applicable_kind` and any other
//  type's another (SwiftCodeMetrics Spec §9.3's null-case table), and a
//  set LCOM4 is at least 1 (§9.3: "`lcom4` is null, never 0"). Split from
//  `SyntaxDraftValueModelTests` at the r2p1-10 bring-up.
//

import Testing

/// The LCOM4 clause admits what design §2.3 and Spec §9.3 allow (design
/// D12: a reference has examples of its own).
@Suite("Syntax draft cohesion clause")
struct SyntaxDraftCohesionClauseTests {
    @Test("""
        LCOM4 is null exactly when a reason is set, one of design §2.3's four in its order: not_applicable_kind for \
        an enum, a protocol or a group, another for any other type; a set LCOM4 is never 0
        """)
    func cohesionClause() {
        let nominal = SyntaxDraftModel.Cohesion(notApplicable: false)
        let kindless = SyntaxDraftModel.Cohesion(notApplicable: true)

        #expect(
            SyntaxDraftModel.lcom4NullReasons
                == ["not_applicable_kind", "no_stored_properties", "fewer_than_two_members", "no_state_use"]
        )
        #expect(nominal.admits(lcom4: 2, nullReason: nil))
        #expect(nominal.admits(lcom4: 1, nullReason: nil))
        #expect(nominal.admits(lcom4: 0, nullReason: nil) == false)
        #expect(nominal.admits(lcom4: -1, nullReason: nil) == false)
        #expect(nominal.admits(lcom4: nil, nullReason: "no_state_use"))
        #expect(nominal.admits(lcom4: 2, nullReason: "no_state_use") == false)
        #expect(nominal.admits(lcom4: nil, nullReason: nil) == false)
        #expect(nominal.admits(lcom4: nil, nullReason: "no_members") == false)
        #expect(nominal.admits(lcom4: nil, nullReason: "not_applicable_kind") == false)
        #expect(kindless.admits(lcom4: nil, nullReason: "not_applicable_kind"))
        #expect(kindless.admits(lcom4: nil, nullReason: "fewer_than_two_members") == false)
        #expect(kindless.admits(lcom4: 1, nullReason: nil) == false)
        #expect(kindless.admits(lcom4: nil, nullReason: nil) == false)
    }
}
