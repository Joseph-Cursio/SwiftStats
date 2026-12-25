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
        struct Pair<Item, Coin> { struct Slot<Money> {} }
        protocol Coins { associatedtype Item; associatedtype Coin }
        protocol MoreCoins: Coins { associatedtype More }
        protocol WhereCoins where Self: Coins {}
        protocol Bag where Item: Sendable { associatedtype Item }
        private struct ArrayLiteralElement: Hashable {}
        extension Set { typealias Coin = Int }
        extension Sequence { typealias Coin = Int }
        extension Array { struct Slot<Money> {} }
        private struct Index {}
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
    ] + [
        "Array where Coin == Element", "Swift.Array where Coin == Element", "Array where (Coin) == Element",
        "Array where Coin.Edge == Element", "Array where Change == Element", "Array where Lib.Coin == Element",
        "Array where Element: Collection, Coin == Element.Element", "Array where Coin: Sendable, Element == Int",
        "Dictionary where Coin == Value, Key == Int", "Optional where Coin == Wrapped",
        "Purse where Coin == Money", "Purse<Int>.Pocket where Coin == Item",
        "Holder where Coin == Item", "Holder where Coin == Self.Item", "Holder where Held == Item",
        "Pair where Item == Lib.Coin", "Bag where Coin == Item",
        "Array.Slot where Money == Index", "Array.Slot where Coin == Money",
        "Collection where Element == ArrayLiteralElement", "Dictionary where Value == ArrayLiteralElement"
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
        "Purse<Coin>", "[Coin]", "Coin?", "Till", "Till where Money == Int", "Change",
        "Array where [Coin] == Element", "Array where Coin? == Element"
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

    @Test("a parameter or nested type of the extended type hides a private type of its name", arguments: [
        "Pair where Coin == Int", "Pair where Coin == Item", "Pair where Item == Coin", "Pair where Coin: Hashable",
        "Pair.Slot where Coin == Money", "Pair.Slot where Money == Coin",
        "Coins where Coin == Item", "Coins where Item == Coin", "Coins where Coin == Int",
        "MoreCoins where Coin == More", "Set where Coin == Element", "Set where Element == Coin",
        "WhereCoins where Coin == Int", "Holder where Self: Coins, Coin == Int",
        "Holder where `Self`: Coins, Coin == Int", "Collection where Coin == Element",
        "Array where Element == ArrayLiteralElement", "ArraySlice where Element == ArrayLiteralElement",
        "ContiguousArray where Element == ArrayLiteralElement", "Set where Element == ArrayLiteralElement"
    ])
    func hiddenByExtendedType(text: String) throws {
        #expect(try Self.levels(in: text) == [.internal, .internal])
    }

    @Test("a private type on the left caps nothing in an extension of a type whose parameters aren't known")
    func unknownExtendedType() throws {
        #expect(try Self.levels(in: "Deque where Coin == Element") == [.internal, .internal])
    }

    @Test("another file's private type, or a name it nests privately, isn't the extended type's", arguments: [
        ("Result where Failure == Never", "private enum Result<Value> { case a }", FunctionAccess.internal),
        ("Result where Success == Coin", "private struct Result<Coin> {}", .fileprivate),
        ("Result where Success == Coin", "private struct Result<T> { struct Coin {} }", .fileprivate),
        (
            "Result where Success == Coin",
            "private struct Result<T> {}\nextension Result { struct Coin {} }", .fileprivate
        ),
        ("Table where T == Coin", "extension Table { private struct Coin {} }", .fileprivate),
        ("Table where T == Coin", "extension Table { fileprivate typealias Coin = Int }", .fileprivate),
        ("Table where T == Coin", "private extension Table { struct Coin {} }", .fileprivate),
        ("Table where T == Coin", "extension Table { typealias Coin = Int }", .internal),
        ("Array where Element == Coin", "extension Array { private struct Coin {} }", .fileprivate),
        ("Array where Element == Coin", "extension Array { typealias Coin = Int }", .internal)
    ])
    func namesOfOtherFiles(extended: String, other: String, expected: FunctionAccess) throws {
        let source = """
            private struct Coin {}
            private struct Failure {}
            struct Table<T> {}
            extension \(extended) { func total() {} }

            """
        let files = [("Sources/Lib/A.swift", source), ("Sources/Lib/B.swift", other + "\n")]
        for ordered in [files, files.reversed()] {
            let records = CollectorHarness.collect(files: ordered.map { (path: $0.0, source: $0.1) })
            #expect(try #require(records.first { $0.name == "total" }).access == expected)
        }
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
