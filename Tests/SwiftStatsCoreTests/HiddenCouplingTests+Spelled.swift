//
//  HiddenCouplingTests+Spelled.swift
//  SwiftStatsCoreTests
//
//  Hidden coupling between methods of types whose names differ only in
//  Unicode form (issue 77): two structs share nothing, two Objective-C
//  classes the index holds as one type share it.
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
        two Objective-C classes that are one type share it: their methods, those of a type nested in the second \
        and a function naming either; a type nested in a struct of a third spelling doesn't
        """)
    func mergedClasses() throws {
        let made = try TemporaryStore("HiddenCoupling")
        defer { made.remove() }
        let plain = try Harness.plain(in: made.store)
        var facts = Harness.Facts()
        facts.pairs = try Self.pairs([
            ("phi", "upsilon"), ("chi", "upsilon"), ("chi", "phi"), ("loneOne", "phi"), ("loneTwo", "phi"),
            ("phi", "psi"), ("psi", "upsilon")
        ], in: plain)
        facts.typeReferences = [Harness.typeReference("loneOne", "Lib", Harness.classNames[0])]
        let snapshot = try Harness.stored(facts, in: made.store)

        #expect(try Harness.verdicts(snapshot, thresholds: SignalThresholds()) == [
            .sharedType, .sharedType, .sharedType, .typeReference, .listed, .listed, .listed
        ])
    }

    @Test("""
        a type nested in a private class isn't nested in an Objective-C class spelled the other way, which has the \
        types nested in a class it stands for
        """, arguments: SpelledTypeTests.orders)
    func privateClass(names: [String]) throws {
        let file = "Sources/Lib/Lib.swift"
        let hidden = TypeIdentity(module: "Lib", typePath: names[0], typeFile: file)
        let inHidden = TypeIdentity(module: "Lib", typePath: names[0] + ".In", typeFile: file)
        let inOther = TypeIdentity(module: "Lib", typePath: names[0] + ".Far", typeFile: "")
        let plain = TypeIdentity(module: "Lib", typePath: names[1], typeFile: "")
        let owners = CouplingOwners(index: try Harness.index(
            of: [hidden, inHidden, inOther, plain],
            objectiveC: [(plain, names[1])]
        ))

        #expect(owners.isNested(inHidden, hidden))
        #expect(owners.isNested(inHidden, plain) == false)
        #expect(owners.isNested(plain, inHidden) == false)
        #expect(owners.isNested(inOther, plain))
    }

    @Test("""
        what is nested in a class without a row of its own is nested in the class that shares its USR, not in one \
        of a third spelling that `@objc(Name)` renames, whichever comes first
        """, arguments: [[0, 1], [1, 0]])
    func renamedClass(order: [Int]) throws {
        // One text in three spellings: `e` with a circumflex and an acute accent.
        let spellings = ["e\u{302}\u{301}a", "\u{1EBF}a", "\u{EA}\u{301}a"]
        let types = spellings.map { TypeIdentity(module: "Lib", typePath: $0, typeFile: "") }
        let inThird = TypeIdentity(module: "Lib", typePath: spellings[2] + ".In", typeFile: "Sources/Lib/Lib.swift")
        let owners = CouplingOwners(index: try Harness.index(
            of: order.map { types[$0] } + [inThird],
            objectiveC: [(types[0], "Zed"), (types[1], spellings[1])]
        ))

        #expect(owners.isNested(inThird, types[1]))
        #expect(owners.isNested(inThird, types[0]) == false)
    }
}
