//
//  ReferenceSitePBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' classes to the site class property's
//  check (M7b, design §5.3): an attribute's name read as plain, as before
//  erratum E10; an extension head's argument read as a signature; and a
//  pattern's second mention not found, as before erratum E7. Each defect
//  changes the classes the product gives a small file.
//

@testable import SwiftStatsCore
import Testing

extension ReferenceSitePBT {
    /// A file with a class of each kind.
    private static let mixed = world([
        SiteSnippet(
            .attributeNameParts,
            "@Boxed<Tag>(Shop.shared) var row: Int",
            [
                .type("Boxed", .attributeName), .type("Tag", .attributeName), .type("Shop", .signature),
                .member("shared")
            ]
        ),
        SiteSnippet(
            .headArgument,
            "extension Boxed<Outer.Inner> {}",
            [.type("Outer", .qualifier), .type("Inner", .extensionHead)]
        ),
        SiteSnippet(
            .casePattern,
            "do {} catch Failure.missing {}",
            [.type("Failure", .plain), .type("Failure", at: "missing", .plain), .enumCase("missing")]
        )
    ])

    @Test("a planted defect's classes fail the site class property's law")
    func defectsDetected() {
        let world = Self.mixed
        let sites = Self.sites(of: world)
        #expect(Self.check(sites, of: world))

        PlantedDefect.expectDetected("an attribute's name read as plain", sourceLocation: #_sourceLocation) {
            Self.check(sites.map { $0 == .attributeName ? .plain : $0 }, of: world)
        }
        PlantedDefect.expectDetected("an extension's head read as a signature", sourceLocation: #_sourceLocation) {
            Self.check(sites.map { $0 == .extensionHead ? .signature : $0 }, of: world)
        }
        PlantedDefect.expectDetected("the mention at a case name not found", sourceLocation: #_sourceLocation) {
            Self.check(sites.dropLast() + [nil], of: world)
        }
    }
}
