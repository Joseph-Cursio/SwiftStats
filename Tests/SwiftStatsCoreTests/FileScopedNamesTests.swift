import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// Which extensions give their members' keys the file because they name
/// something private to it (PRD §6.1, issue 133), and which don't.
@Suite("Extensions that name something private")
struct FileScopedNamesTests {
    /// The declarations every extension here can name.
    private static let declarations = """
        import Other
        struct Purse<Money> { private struct Slot {}; struct Pocket<Item> {} }
        struct Plain {}
        private struct Coin { struct Edge {} }
        private struct Stack<Money> { struct Top {} }
        private struct `Default` {}
        private protocol Shiny {}
        private typealias Change = Int
        private enum Mint { typealias Mark = Int }
        protocol Holder { associatedtype Item }
        extension Holder { fileprivate typealias Held = Int }
        extension Lib.Plain { private struct Hidden {} }
        extension Purse<Int> { private struct Zip {} }
        private extension Holder { typealias Kept = Int }
        extension [Int] { fileprivate struct Slab {} }
        extension Optional { fileprivate struct Gap {} }
        extension Swift::Dictionary { fileprivate struct Row {} }
        enum Lib { fileprivate struct Plate {} }
        public struct Local { func made() { struct Inner {} } }
        private struct É {}

        """

    /// The key's file part of a function in `extension <text>`; empty when
    /// it has none.
    private static func filePart(of text: String) throws -> String {
        let records = CollectorHarness.collect(declarations + "extension \(text) { func total() {} }\n")
        let key = try #require(records.first { $0.name == "total" }).key
        return String(key.dropFirst("Lib::\(text)::func total()".count))
    }

    @Test("a member of an extension that names something private to the file has the file in its key", arguments: [
        "Array where Element == Coin", "Array where Element == Coin.Edge", "Array where Element == [Coin?]",
        "Array where Element == Lib.Coin", "Array where Element == Lib::Coin", "Array where Element: Shiny",
        "Array where Element: Sendable & Shiny", "Array where Element == Change", "Array where Element == Mint.Mark",
        "Array where Element: Collection, Element.Element == Coin", "Array where Element == `Coin`",
        "Array where Element == Default", "Array where Element == Purse<Coin>", "Array where Element == Plain.Hidden",
        "Array where Element == Purse<Int>.Slot", "Array where Element == Purse.Zip", "Array where Element == É",
        "Purse<Coin>", "Purse<Coin>.Pocket", "[Coin]", "Coin?", "[String: Coin]",
        "Stack<Int>", "Stack<Int>.Top", "Lib.Stack<Int>", "Lib.Coin", "Lib::Coin", "Coin.Edge", "Change",
        "Holder where Item == Held", "Holder where Item == Kept", "Purse where Money == Slot",
        "[Int].Slab", "[String: [Int].Slab]", "Array where Element == Array<Int>.Slab", "Int?.Gap",
        "[Int] where Element == Slab", "Swift::Dictionary.Row", "Lib.Plate"
    ])
    func namesPrivate(text: String) throws {
        #expect(try Self.filePart(of: text) == " @ Sources/Lib/File.swift")
    }

    @Test("a member of any other extension has no file in its key", arguments: [
        "Array where Element == Plain", "Array where Element == Other.Coin", "Array where Element == Other::Coin",
        "Array where Element == Plain.Coin", "Array where Element == Slot", "Array where Element == Inner",
        "Array where Element == E\u{301}", "Purse<Int>", "Purse<Slot>", "Plain", "Lib.Plain", "Other.Stack<Int>",
        "Holder where Item == Hidden", "Purse.Pocket where Item == Slot", "Array where Element == Plate",
        "[Int].Plate", "Other::Array.Slab"
    ])
    func namesNothingPrivate(text: String) throws {
        #expect(try Self.filePart(of: text).isEmpty)
    }

    @Test("a target whose name isn't a module's name is named by its module's")
    func hyphenatedTarget() throws {
        let source = "private struct Coin {}\nextension Array where Element == my_lib.Coin { func total() {} }\n"
        let tree = Parser.parse(source: source)
        let context = FileContext(
            module: "my-lib",
            file: "Sources/my-lib/File.swift",
            isTestTarget: false,
            testCaseClasses: [],
            converter: SourceLocationConverter(fileName: "File.swift", tree: tree),
            firstLineColumnOffset: 0
        )
        let key = try #require(FunctionCollector.collect(tree, context: context).first).key

        #expect(key == "my-lib::Array where Element == my_lib.Coin::func total() @ Sources/my-lib/File.swift")
    }

    @Test("a type and a function in such an extension follow it, and naming one only as a conformance doesn't count")
    func nesting() {
        let source = """
            private protocol Shiny {}
            extension Array: Shiny where Element: Equatable { func plain() {} }
            extension Array where Element: Shiny {
                struct Pile { func height() { func inner() {} } }
            }

            """
        let pile = "Lib::Array where Element: Shiny.Pile::func height() @ Sources/Lib/File.swift"

        #expect(CollectorHarness.keys(source) == [
            "Lib::Array where Element: Equatable::func plain()", pile, pile + " / func inner()"
        ])
    }

    @Test("adding a file with the same extension of its own private type changes no key and warns of none")
    func addedFile() {
        let source = "private struct Coin {}\nextension Array where Element == Coin { func total() -> Int { count } }\n"
        let bag = CollectorHarness.collect(source, file: "Sources/Lib/Bag.swift")
        let till = CollectorHarness.collect(source, file: "Sources/Lib/Till.swift")
        let both = KeyCollisions.resolve(bag + till)

        #expect(both.records == bag + till)
        #expect(both.warnings.isEmpty)
    }
}
