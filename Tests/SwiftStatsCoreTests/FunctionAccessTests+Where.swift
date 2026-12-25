@testable import SwiftStatsCore
import Testing

/// What an extension's `where` clause does to its members' access (PRD
/// §7.5): one that requires something private to the file caps them at
/// `fileprivate`, and one that only has it inside another type doesn't. The
/// level of each case was asked of swiftc 6.4.4.
extension FunctionAccessTests {
    /// The declarations every extension here can name.
    private static let requirable = """
        struct Purse<Money> { struct Pocket<Item> {} }
        struct Plain {}
        private struct Coin { struct Edge {} }
        extension Coin { struct Late {} }
        private struct `Default` {}
        private protocol Shiny {}
        private typealias Change = Int
        private typealias Till = Purse<Int>
        private enum Mint { typealias Mark = Int }
        protocol Holder { associatedtype Item }
        extension Holder { fileprivate typealias Held = Int }

        """

    /// The level of a function in `extension <text>` with no modifier, by
    /// its record and by the API surface.
    private static func levels(in text: String) throws -> [FunctionAccess] {
        let source = requirable + "extension \(text) { func total() {} }\n"
        let record = try #require(CollectorHarness.collect(source).last)
        let declaration = try #require(CollectorHarness.declarations(source).last)
        return [record.access, FunctionAccess(declaration.access)]
    }

    @Test("a where clause that requires something private to the file makes the members fileprivate", arguments: [
        "Array where Element == Coin", "Array where Element == (Coin)",
        "Array where Element == Coin.Edge", "Array where Element == Coin.Late", "Array where Element == Lib.Coin",
        "Array where Element == Lib::Coin", "Array where Element == `Coin`", "Array where Element == Default",
        "Array where Element: Shiny", "Array where Element: Sendable & Shiny", "Array where Element == Change",
        "Array where Element: Sendable & (Shiny)", "Array where Element: Sendable, Element: Shiny",
        "Array where Element == Mint.Mark", "Array where Element: Collection, Element.Element == Coin",
        "Holder where Item == Held", "Holder where Item == Plain, Self: Shiny",
        "Dictionary where Value == Coin, Key == Int"
    ])
    func requiresPrivate(text: String) throws {
        #expect(try Self.levels(in: text) == [.fileprivate, .fileprivate])
    }

    @Test("a private type inside another type, or in the extended type, leaves the members internal", arguments: [
        "Array where Element == Plain", "Array where Element == [Coin]", "Array where Element == [String: Coin]",
        "Array where Element == Coin?", "Array where Element == Purse<Coin>",
        "Array where Element == Purse<Coin>.Pocket<Int>", "Array where Element == Till.Pocket<Int>",
        "Array where Element == (Coin, Int)", "Array where Element == (Coin) -> Void",
        "Array where Element == any Shiny", "Array where Element == Coin.Type",
        "Purse<Coin>", "[Coin]", "Coin?", "Till", "Till where Money == Int", "Change"
    ])
    func namesPrivateIndirectly(text: String) throws {
        #expect(try Self.levels(in: text) == [.internal, .internal])
    }

    @Test("a private type called like the parameter a where clause constrains caps nothing", arguments: [
        ("Key", "Dictionary where Key == String, Value == Int"), ("Value", "Dictionary where Value == Int"),
        ("Element", "Array where Element == Int"), ("Element", "Array where Element: Hashable"),
        ("Failure", "Result where Failure == Never"), ("ID", "Identifiable where ID == Int")
    ])
    func namesakeOfParameter(name: String, extended: String) throws {
        let source = "private enum \(name) {}\npublic extension \(extended) { func total() {} }\n"

        #expect(try #require(CollectorHarness.collect(source).last).access == .public)
        #expect(try #require(CollectorHarness.declarations(source).last).access == .public)
    }

    @Test("such a cap keeps a private member private, and holds for the members of a type nested in the extension")
    func cappedMembers() {
        let source = """
            private struct Coin {}
            extension Array where Element == Coin {
                private func hidden() {}
                struct Pile { func height() {} }
            }

            """
        let access = Dictionary(uniqueKeysWithValues: CollectorHarness.collect(source).map { ($0.name, $0.access) })

        #expect(access == ["hidden": .private, "height": .fileprivate])
    }
}
