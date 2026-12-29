@testable import SwiftStatsCore
import Testing

/// The table of site contexts, checked against itself and against classes
/// worked out by hand from the words of M7b's design, §5.3 with errata E6,
/// E7, E10 and E18. The author of the table and of these tests had not read
/// `ReferenceSite`, its tests, or the checker's own site classes, but for
/// `selectedPatterns`, which came later; nothing here asks the product for
/// a class.
@Suite("Site snippet table")
struct SiteSnippetTableTests {
    /// The table's row for `text`, a snippet with the least in its joints.
    static func row(_ text: String) -> SiteSnippet? {
        SiteSnippetGen.contexts.first { $0.isParsed && $0.text(filling: []) == text }
    }

    /// The mentions of the row for `text`, spelled `name=class`, or
    /// `name@place=class` where the two differ.
    static func classes(_ text: String) -> String? {
        row(text).map { snippet in
            snippet.marks.compactMap { mark in
                let label = mark.name == mark.place ? mark.name : "\(mark.name)@\(mark.place)"
                switch mark.expected {
                case .notAsked:
                    return nil

                case .notFound:
                    return "\(label)=lost"

                case .site(let site):
                    return "\(label)=\(site)"
                }
            }
            .joined(separator: " ")
        }
    }

    @Test("a qualifier is a base before a nested type, never the last part or one before a static", arguments: [
        ("let row:Outer.Middle.Inner", "Outer=qualifier Middle=qualifier Inner=plain"),
        ("let row:Outer<Shop>.Inner", "Outer=qualifier Shop=plain Inner=plain"),
        ("let row:Outer.Inner.Type", "Outer=qualifier Inner=plain"),
        ("Outer.Inner()", "Outer=qualifier Inner=plain"),
        ("let row = Outer.Inner()", "Outer=qualifier"),
        ("Shop.open()", "Shop=plain"),
        ("let row = Outer.Middle.shared", "Outer=qualifier Middle=plain"),
        ("let row = Outer.Middle<Shop>.Inner()", "Outer=qualifier Middle=qualifier Shop=plain Inner=plain")
    ])
    func qualifiers(text: String, classes: String) {
        #expect(Self.classes(text) == classes)
    }

    @Test("a qualifier wins over a default value, an attribute's name and an extension's head", arguments: [
        ("func open(row:Int = Outer.Inner()){}", "Outer=qualifier Inner=signature"),
        ("@Space.Inner var row:Int", "Space=qualifier Inner=attributeName"),
        ("extension Boxed<Outer.Inner>{}", "Outer=qualifier Inner=extensionHead"),
        ("@Tagged(row:Outer.Inner()) func open(){}", "Tagged=attributeName Outer=qualifier Inner=signature")
    ])
    func qualifierFirst(text: String, classes: String) {
        #expect(Self.classes(text) == classes)
    }

    @Test("an attribute's name is a signature in a default value or arguments, and wins over a head", arguments: [
        ("func open(row:Int = {@Desk in 1}()){}", "Desk=signature"),
        ("@Tagged({@Desk in 1}) var row:Int", "Tagged=attributeName Desk=signature"),
        ("extension Crate where Element == @Desk (Shop) -> Void{}", "Desk=attributeName Shop=extensionHead"),
        ("@Boxed<Tag>(Shop.shared) var row:Desk", "Boxed=attributeName Tag=attributeName Shop=signature Desk=plain")
    ])
    func attributeNames(text: String, classes: String) {
        #expect(Self.classes(text) == classes)
    }

    @Test("only a parameter's default value is a signature, and only an extension's head is one", arguments: [
        ("func open(row:Desk = Shop()) -> Tag{}", "Desk=plain Shop=signature Tag=plain"),
        ("let row = Shop.shared", "Shop=plain"),
        ("extension Crate where Element:Shop{}", "Shop=extensionHead"),
        ("struct Host<Element> where Element:Shop{}", "Shop=plain"),
        ("extension Crate{func open() where Element:Shop{}}", "Shop=plain"),
        ("extension Crate:Boxed<Shop>{}", "Boxed=plain Shop=plain")
    ])
    func signaturesAndHeads(text: String, classes: String) {
        #expect(Self.classes(text) == classes)
    }

    @Test("a pattern's base is no qualifier, and a mention at the case name is classed at the base", arguments: [
        ("do{try open()} catch Failure.missing{}", "Failure=plain Failure@missing=plain"),
        ("do{try open()} catch Outer.Failure.missing{}", "Outer=qualifier Failure=plain Failure@missing=plain"),
        ("do{try open()} catch Boxed<Shop>.missing{}", "Boxed=plain Shop=plain Boxed@missing=plain"),
        ("do{try open()} catch Plainly.missing{}", "Failure@missing=plain"),
        ("do{try open()} catch Outer.Away.missing{}", "Outer=qualifier Failure@missing=plain"),
        ("func open(row:Int = {if case Outer.Away.missing = code{}}()){}", "Outer=qualifier Failure@missing=signature")
    ])
    func patterns(text: String, classes: String) {
        #expect(Self.classes(text) == classes)
    }

    @Test("a pattern's base has the same class when a module selector stands before the case", arguments: [
        ("do{try open()} catch Failure.Core::missing{}", "Failure=plain Failure@Core=plain"),
        ("do{try open()} catch Boxed<Shop>.Core::missing{}", "Boxed=plain Shop=plain Boxed@Core=plain"),
        ("do{try open()} catch Plainly.Core::missing{}", "Failure@Core=plain"),
        (
            "func open(row:Int = {if case Outer.Failure.Core::missing = code{}}()){}",
            "Outer=qualifier Failure=signature Failure@Core=signature"
        )
    ])
    func selectedPatterns(text: String, classes: String) {
        #expect(Self.classes(text) == classes)
    }

    @Test("an explicit initialiser names no nested type, and a typealias counts as a type", arguments: [
        ("let row = Ledger.init(count:1)", "Ledger=plain"),
        ("let row = Outer.Ledger.init(count:1)", "Outer=qualifier Ledger=plain"),
        ("func open(row:Int = Outer.Ledger.init(count:1)){}", "Outer=qualifier Ledger=signature"),
        ("let row = Depot.Away.make()", "Depot=qualifier"),
        ("let row = Depot.Away.self", "Depot=qualifier"),
        ("let row = Depot.Middle.Away.make()", "Depot=qualifier Middle=qualifier")
    ])
    func rulings(text: String, classes: String) {
        #expect(Self.classes(text) == classes)
    }

    @Test("a module's mention is of the name after the selector, and a mention with no token is lost", arguments: [
        ("let row:Core::Outer.Inner", "Outer@Core=qualifier Inner=plain"),
        ("let row = Outer.Core::Inner.self", "Outer=qualifier Inner@Core=plain"),
        ("let row:/*Shop*/Shop", "Shop=lost"),
        ("let row = Failure.missing", "Failure=plain")
    ])
    func selectorsAndLost(text: String, classes: String) {
        #expect(Self.classes(text) == classes)
    }
}
