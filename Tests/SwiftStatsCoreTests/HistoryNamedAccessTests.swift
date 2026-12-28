@testable import SwiftStatsCore
import Testing

/// Commits that change the access of what an extension names, not of its
/// members (PRD §7.13, issue 133): the members' keys gain or lose their
/// file, but nobody touched the members.
@Suite("History when what an extension names becomes private")
struct HistoryNamedAccessTests {
    /// The file the tests change.
    private static let file = "Sources/Lib/Bag.swift"

    /// The one family of a repository whose file holds `first` in one
    /// commit and `second` in the next, both called fixes. The first one
    /// adds the family, so it never counts as a fix of it.
    private static func family(first: String, second: String) throws -> FamilyHistory {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        for (day, text) in [first, second].enumerated() {
            try repository.write([file: text])
            try repository.commit("Fix the names", day: day)
        }
        let families = try repository.history().families
        #expect(families.count == 1)
        return try #require(families.first)
    }

    @Test("a function other files see all along isn't changed by it", arguments: [
        ("Change", "typealias Change = Int"), ("Array<Coin>", "struct Coin {}")
    ], [true, false])
    func visible(named: (extended: String, declaration: String), isPrivateFirst: Bool) throws {
        let member = "extension \(named.extended) {\n    func total() -> Int { 1 }\n}\n"
        let texts = ["private \(named.declaration)\n\(member)", "\(named.declaration)\n\(member)"]
        let family = try Self.family(first: texts[isPrivateFirst ? 0 : 1], second: texts[isPrivateFirst ? 1 : 0])

        #expect(family.family.hasSuffix(" @ \(Self.file)") == (isPrivateFirst == false))
        #expect(family.allChanges == 1)
        #expect(family.fixes == 0)
        #expect(family.tracedBy == .fileScopedKey)
    }

    @Test("a function whose key another one in its file shares for a while isn't changed by it")
    func sharedForAWhile() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        let copy = { (word: String) in
            "func total() -> Int {\n    print(\"\(word)\")\n    let sum = \(word.count)\n    return sum\n}\n"
        }
        for (day, text) in [copy("first"), copy("first") + copy("another"), copy("first")].enumerated() {
            try repository.write([Self.file: text])
            try repository.commit("Fix the totals", day: day)
        }
        let family = try #require(try repository.history().families.first)

        #expect(family.family == "Lib::func total() -> Int")
        #expect(family.allChanges == 1)
    }

    @Test("a function that itself stops or starts being visible is", arguments: [
        ("func total() -> Int { 1 }\n", "private func total() -> Int { 1 }\n"),
        ("var total: Int { 1 }\n", "private var total: Int { 1 }\n"),
        (
            "struct Coin {}\nextension Coin { func total() {} }\n",
            "private struct Coin {}\nextension Coin { func total() {} }\n"
        ),
        (
            "typealias Change = Int\nextension Array where Element == Change { func total() {} }\n",
            "private typealias Change = Int\nextension Array where Element == Change { func total() {} }\n"
        )
    ], [true, false])
    func hidden(texts: (visible: String, hidden: String), isHiddenFirst: Bool) throws {
        let family = try Self.family(
            first: isHiddenFirst ? texts.hidden : texts.visible,
            second: isHiddenFirst ? texts.visible : texts.hidden
        )

        #expect(family.allChanges == 2)
        #expect(family.fixes == 1)
    }
}
