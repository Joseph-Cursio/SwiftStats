//
//  HiddenCouplingTests+Spelled.swift
//  SwiftStatsCoreTests
//
//  Hidden coupling between methods of types whose names differ only in
//  Unicode form: two structs share nothing (issue 77), and neither do two
//  Objective-C classes, whose USRs `String`'s `==` reads as equal (issue 71).
//

@testable import SwiftStatsCore
import Testing

extension HiddenCouplingTests {
    @Test("""
        two types whose names differ only in Unicode form share nothing: their methods depend on each other only \
        when one names the other's type, and a nested type's only on the type it is in
        """)
    func spelledTypes() throws {
        let made = try TemporaryStore("HiddenCoupling")
        defer { made.remove() }
        let plain = try Harness.plain(in: made.store)
        var facts = Harness.Facts()
        facts.pairs = try Self.pairs([
            ("rho", "sigma"), ("rho", "tau"), ("sigma", "tau"), ("loneOne", "rho"), ("loneOne", "sigma")
        ], in: plain)
        facts.typeReferences = [
            Harness.typeReference("rho", "Lib", SpelledFacts.composed),
            Harness.typeReference("loneOne", "Lib", SpelledFacts.decomposed)
        ]
        let snapshot = try Harness.stored(facts, in: made.store)

        #expect(try Harness.verdicts(snapshot, thresholds: SignalThresholds()) == [
            .listed, .listed, .sharedType, .listed, .typeReference
        ])
    }

    @Test("""
        two Objective-C classes whose names differ only in Unicode form share nothing: a type nested in one shares \
        a type with it alone, and a function naming one depends on that one's methods
        """)
    func spelledClasses() throws {
        let made = try TemporaryStore("HiddenCoupling")
        defer { made.remove() }
        let plain = try Harness.plain(in: made.store)
        var facts = Harness.Facts()
        facts.pairs = try Self.pairs([
            ("phi", "upsilon"), ("chi", "upsilon"), ("chi", "phi"), ("loneOne", "upsilon"), ("loneOne", "phi"),
            ("phi", "psi"), ("psi", "upsilon")
        ], in: plain)
        facts.typeReferences = [Harness.typeReference("loneOne", "Lib", Harness.classNames[0])]
        let snapshot = try Harness.stored(facts, in: made.store)

        #expect(try Harness.verdicts(snapshot, thresholds: SignalThresholds()) == [
            .listed, .listed, .sharedType, .typeReference, .listed, .listed, .listed
        ])
    }
}
