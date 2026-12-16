//
//  ReferenceSiteTests+Attributes.swift
//  SwiftStatsCoreTests
//
//  The site class of a type mentioned in an attribute's name (M7b, design
//  §5.3, erratum E10).
//

@testable import SwiftStatsCore
import Testing

/// Attribute names among the site classes.
extension ReferenceSiteTests {
    @Test("""
        an attribute's name, its generic arguments and a qualified name's last part are attribute names, on a \
        declaration, a parameter, an accessor, a closure or a function type; a qualifier in the name, and an \
        attribute in a default value or in another attribute's arguments, keep their own class
        """)
    func attributeNames() throws {
        let source = """
            @Desk struct Teller {
                @Boxed<Tag> var boxed = 1
                @Space.Inner var inner = 1
                func lines(@Lines body: () -> Page) {}
                var page: Page { @Lines get { Page() } }
                let run: @Desk () -> Void
                func go(then: @Desk () -> Void = { @Desk in }) { let work = { @Desk in } }
                @Marker({ @Desk in }) func marked() {}
            }
            """
        let found = try Self.sites(
            [
                ("Desk", 0), ("Boxed", 0), ("Tag", 0), ("Space", 0), ("Inner", 0), ("Lines", 0), ("Page", 0),
                ("Lines", 1), ("Desk", 1), ("Desk", 2), ("Desk", 3), ("Desk", 4), ("Marker", 0), ("Desk", 5)
            ],
            in: source,
            marked: false,
            members: []
        )
        #expect(found == [
            .attributeName, .attributeName, .attributeName, .qualifier, .attributeName, .attributeName, .plain,
            .attributeName, .attributeName, .attributeName, .signature, .attributeName, .attributeName, .signature
        ])
    }
    @Test("an attribute's name in an extension's head is an attribute name; a type beside it there is the head's")
    func attributeNamesInExtensionHeads() throws {
        let source = """
            extension Crate where Element == @Desk () -> Badge {}
            extension Holder<@Desk () -> Badge> {}
            """
        let found = try Self.sites(
            [("Desk", 0), ("Badge", 0), ("Desk", 1), ("Badge", 1)],
            in: source,
            marked: false,
            members: []
        )
        #expect(found == [.attributeName, .extensionHead, .attributeName, .extensionHead])
    }
}
