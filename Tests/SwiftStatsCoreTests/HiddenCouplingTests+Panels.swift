//
//  HiddenCouplingTests+Panels.swift
//  SwiftStatsCoreTests
//
//  Hidden coupling between methods of a class with an Objective-C USR
//  (issue 111): its members share a type whatever kind of USR each has.
//

@testable import SwiftStatsCore
import Testing

extension HiddenCouplingTests {
    @Test("""
        methods of a class that inherits from NSObject share its type, `@objc` or not, in its body, by a typealias \
        and in another target's extension, and with a type nested in it; a class whose name begins with its name, \
        and an extension of NSObject, share none
        """)
    func panels() throws {
        let made = try TemporaryStore("HiddenCoupling")
        defer { made.remove() }
        let plain = try Harness.plain(in: made.store)
        var facts = Harness.Facts()
        facts.pairs = try Self.pairs([
            ("raise", "lower"), ("raise", "tap"), ("raise", "slide"), ("tap", "poke"), ("fold", "slide"),
            ("raise", "trim"), ("raise", "widen"), ("stray", "poke"), ("stray", "raise")
        ], in: plain)
        let snapshot = try Harness.stored(facts, in: made.store)

        #expect(try Harness.verdicts(snapshot, thresholds: SignalThresholds()) == [
            .sharedType, .sharedType, .sharedType, .sharedType, .sharedType, .sharedType, .listed, .listed, .listed
        ])
    }

    @Test("a function that names a class with an Objective-C USR depends on its methods, `@objc` or not")
    func panelReferences() throws {
        let made = try TemporaryStore("HiddenCoupling")
        defer { made.remove() }
        let plain = try Harness.plain(in: made.store)
        var facts = Harness.Facts()
        facts.pairs = try Self.pairs([
            ("panelUser", "raise"), ("panelUser", "slide"), ("panelUser", "poke"), ("panelUser", "widen")
        ], in: plain)
        facts.typeReferences = [Harness.typeReference("panelUser", "Lib", "Panel")]
        let snapshot = try Harness.stored(facts, in: made.store)

        #expect(try Harness.verdicts(snapshot, thresholds: SignalThresholds()) == [
            .typeReference, .typeReference, .typeReference, .listed
        ])
    }
}
