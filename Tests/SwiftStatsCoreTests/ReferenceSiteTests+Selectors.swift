//
//  ReferenceSiteTests+Selectors.swift
//  SwiftStatsCoreTests
//
//  The site class of a type written after a module selector (`Core::Desk`,
//  M7b, design §5.3): the index files the mention, and a member's, at the
//  selector's module.
//

@testable import SwiftStatsCore
import Testing

/// Module selectors among the site classes.
extension ReferenceSiteTests {
    /// The site of the type `name` the index files at the `ordinal`-th
    /// `Core` of `source`, with the package types `members` filed at the
    /// `Core`s of those ordinals.
    private static func selectedSite(
        _ name: String,
        at ordinal: Int,
        in source: String,
        members: [Int]
    ) throws -> ReferenceSite? {
        let filed = { (name: String, usr: String, ordinal: Int) in
            occurrence(
                name,
                usr: usr,
                kind: IndexSymbolKind.struct,
                at: try position(of: "Core", ordinal, in: source, shift: 0)
            )
        }
        var classifier = ReferenceSite.Classifier(
            parsed: [path: try parsed(source, marked: false)],
            occurrences: [path: try members.map { try filed("Inner", "s:Inner", $0) }]
        ) { $0.usr == "s:Inner" }
        let mention = try filed(name, "s:" + name, ordinal)
        return classifier.site(of: OccurrenceFacts.Located(file: path, occurrence: mention))
    }

    @Test("""
        a type written after a module selector has the class it has after a dot: an attribute's name, a default \
        value, an extension's argument, a qualifier or a plain mention, also for a type named as its module is
        """)
    func moduleSelectors() throws {
        let source = """
            struct User {
                @Core::Desk var value = 1
                func run(policy: Any.Type = Core::Policy.self) {}
                var plain: Core::Outer?
                var nested: Core::Outer.Inner?
                var same: Core::Core
                var escaped: Core::`Type`
            }
            extension Holder<Core::Tag> {}
            """
        let mentions = [
            ("Desk", 0), ("Policy", 1), ("Outer", 2), ("Outer", 3), ("Core", 4), ("Type", 6), ("Tag", 7)
        ]
        let found = try mentions.map { try Self.selectedSite($0.0, at: $0.1, in: source, members: []) }

        #expect(found == [.attributeName, .signature, .plain, .qualifier, .plain, .plain, .extensionHead])
        #expect(try Self.selectedSite("Other", at: 0, in: source, members: []) == nil)
    }

    @Test("a member type written after a selector makes its base a qualifier, in a type and in an expression")
    func selectedMembers() throws {
        let source = """
            func run() {
                _ = Core::Outer.Core::Inner.self
                _ = Core::Outer.Core::shared
                let made: Core::Outer.Core::Inner
            }
            """
        let found = try [0, 2, 4].map { try Self.selectedSite("Outer", at: $0, in: source, members: [1]) }

        #expect(found == [.qualifier, .plain, .qualifier])
        #expect(try Self.selectedSite("Inner", at: 1, in: source, members: [1]) == .plain)
    }
}
