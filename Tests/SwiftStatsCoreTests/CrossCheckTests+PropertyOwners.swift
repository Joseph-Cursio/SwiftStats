//
//  CrossCheckTests+PropertyOwners.swift
//  SwiftStatsCoreTests
//
//  Rule 13's owner of a local type that a stored property of another local
//  type declares (M7b, design §6.3 row 13, issue 189), and its nesting
//  family. Each owner is the one a `scan --index` of the same source gives
//  M7's edge.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckTests {
    /// A source where `Held`, a local type, names `Alpha`, and the type M7
    /// credits with it.
    struct PropertyOwner: Sendable, CustomTestStringConvertible {
        /// Where `Held` is.
        let testDescription: String
        /// The type M7 credits.
        let owner: String
        /// The source, without `Alpha` and `Wrapped`.
        let source: String
    }

    /// `Held`'s declaration in a closure that is called.
    private static let held = "{ struct Held { let alpha: Alpha }; return 1 }()"

    /// Every place tried.
    static let propertyOwners = [
        PropertyOwner(
            testDescription: "an initial value",
            owner: "Host",
            source: "struct Host { func run() { struct Outer { let value: Int = \(held) } } }"
        ),
        PropertyOwner(
            testDescription: "a static property's initial value",
            owner: "Host",
            source: "struct Host { func run() { struct Outer { static let value: Int = \(held) } } }"
        ),
        PropertyOwner(
            testDescription: "an initial value whose closure branches",
            owner: "Host",
            source: """
                struct Host { func run() { struct Outer {
                    let value: Int = { struct Held { let alpha: Alpha }; if Bool.random() { return 2 }; return 1 }()
                } } }
                """
        ),
        PropertyOwner(
            testDescription: "a property's attribute",
            owner: "Host",
            source: """
                struct Host { func run() { struct Outer {
                    @Wrapped(make: { struct Held { let alpha: Alpha }; return 1 }) var value: Int
                } } }
                """
        ),
        PropertyOwner(
            testDescription: "a property of a type nested in the local type",
            owner: "Host",
            source: "struct Host { func run() { struct Outer { struct Deep { let value: Int = \(held) } } } }"
        ),
        PropertyOwner(
            testDescription: "an initial value inside another",
            owner: "Host",
            source: """
                struct Host { func run() { struct Outer {
                    let value: Int = { struct Middle { let inner: Int = \(held) }; return 1 }()
                } } }
                """
        ),
        PropertyOwner(
            testDescription: "an initial value inside a top-level type's",
            owner: "Host",
            source: """
                struct Host { let value: Int = { struct Outer { let inner: Int = \(held) }; return 1 }() }
                """
        ),
        PropertyOwner(
            testDescription: "an initial value in a local type's method",
            owner: "Outer",
            source: """
                struct Host { func run() { struct Outer { func deep() {
                    struct Middle { let value: Int = \(held) }
                } } } }
                """
        ),
        PropertyOwner(
            testDescription: "an enum case's default value, which M7 credits to the enum",
            owner: "Outer",
            source: "struct Host { func run() { enum Outer { case one(Int = \(held)) } } }"
        ),
        PropertyOwner(
            testDescription: "a global's initial value, where nothing is around the first local type",
            owner: "Outer",
            source: "let global: Int = { struct Outer { let value: Int = \(held) }; return 1 }()"
        ),
        PropertyOwner(
            testDescription: "top-level code, two deep",
            owner: "Outer",
            source: """
                if Bool.random() { struct Outer {
                    let value: Int = { struct Middle { let inner: Int = \(held) }; return 1 }()
                } }
                """
        ),
        PropertyOwner(
            testDescription: "a global's initial value, in a type nested in the first local type",
            owner: "Outer",
            source: "let global: Int = { struct Outer { struct Deep { let value: Int = \(held) } }; return 1 }()"
        ),
        PropertyOwner(
            testDescription: "a global whose name holds a slash",
            owner: "Outer",
            source: "let `one / two`: Int = { struct Outer { let value: Int = \(held) }; return 1 }()"
        ),
        PropertyOwner(
            testDescription: "a local type's method named as an initial value's key ends",
            owner: "Outer",
            source: """
                struct Host { func run() { struct Outer { func `value = <initializer>`() {
                    struct Held { let alpha: Alpha }
                } } } }
                """
        ),
        PropertyOwner(
            testDescription: "a local type nested in another, in a global's initial value",
            owner: "Outer",
            source: "let global: Int = { struct Outer { struct Held { let alpha: Alpha } }; return 1 }()"
        )
    ]

    @Test(
        "rule 13 from source: a local type in a local type's stored property is credited as M7 does",
        arguments: propertyOwners
    )
    func propertyOwner(_ example: PropertyOwner) throws {
        let source = """
            \(example.source)
            struct Alpha {}
            @propertyWrapper struct Wrapped { var wrappedValue = 0; init(make: () -> Int) {} }
            """
        var facts = try Self.sourceFacts(source, owner: example.owner)
        // The index row of the property's own edge to its wrapper isn't here.
        facts.syntaxEdges.removeAll { $0.target.typePath == "Wrapped" }

        let holder = try #require(facts.syntaxEdges.first { $0.target.typePath == "Alpha" }).source.typePath
        #expect(Self.edgeKinds(facts) == [
            "index \(example.owner) localTypePlacement", "syntax \(holder) localTypePlacement"
        ])
        #expect(Self.matchesReference(facts))
    }

    /// In a free function no local type has an owner, so only the types
    /// around the initial values tell the family.
    @Test("nestingFamily: a local type and those its stored property's initial value declares, at any depth")
    func propertyFamily() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let outer = CrossCheckSamples.local("Core", "Outer", in: "Core.free()")
        let context = "Core::<context> Core::func free() / Outer::let value: Int = <initializer>"
        let middle = CrossCheckSamples.local("Core", "Middle", in: context)
        let leaf = CrossCheckSamples.local("Core", "Leaf", in: "\(context) / Middle::let inner: Int = <initializer>")
        var facts = Self.ownedFacts(leaf, file: "Host.swift", line: 4, owner: host)
        facts.syntaxEdges = []
        for (local, line) in [(outer, 2), (middle, 3)] {
            facts.syntaxTypes.append(Self.placed(local, file: "Host.swift", line: line))
            facts.addIndex(local, cycle: nil)
        }
        facts.functionTypes["Core.free()"] = CrossCheckFacts.FunctionType(module: "Core", typePath: nil, typeFile: nil)
        facts.typeRecords = [(outer, 2...8), (middle, 3...7), (leaf, 4...6)].map { local, lines in
            CrossCheckSamples.record(of: local, file: "Host.swift", lines: lines, ifConfig: false)
        }
        facts.typeEdges = [middle, outer].map { target in
            CrossCheckSamples.row(leaf, target, mask: CrossCheckSamples.plainMention)
        }

        #expect(Self.listings(facts, in: .edges) == [
            Self.edgeListing("index", .nestingFamily, leaf, middle),
            Self.edgeListing("index", .nestingFamily, leaf, outer)
        ])
        #expect(Self.matchesReference(facts))
    }

    /// No source gives two such records. The search for an owner has to end
    /// all the same.
    @Test("rule 13: two local types whose records have one range, each in the other's property, have no owner")
    func propertyCircle() {
        let host = CrossCheckSamples.nominal("Core", "Host")
        let context = "Core::Other::let value: Int = <initializer>"
        let leaf = CrossCheckSamples.local("Core", "Leaf", in: context)
        let other = CrossCheckSamples.local("Core", "Other", in: "Core::Leaf::let value: Int = <initializer>")
        var facts = Self.ownedFacts(leaf, file: "Host.swift", line: 3, owner: host)
        facts.syntaxTypes.append(Self.placed(other, file: "Host.swift", line: 3))
        facts.typeRecords = [leaf, other].map { local in
            CrossCheckSamples.record(of: local, file: "Host.swift", lines: 3...5, ifConfig: false)
        }

        #expect(Self.listings(facts, in: .edges) == Self.ownedListings(.unclassified, local: leaf, owner: host))
        #expect(Self.matchesReference(facts))
    }
}
