import Foundation
@testable import SwiftStatsCore
import Testing

/// Functions whose key two files of a module share (PRD §6.1, §7.13): the
/// scan tells them apart by adding each one's file, and history follows each
/// in its own file.
@Suite("History of functions that share a key")
struct HistorySharedKeyTests {
    /// The files the tests share a key between.
    static let (bag, till) = ("Sources/Lib/Bag.swift", "Sources/Lib/Till.swift")

    /// The member as the scan keys it in `file`.
    static func total(_ file: String) -> String {
        "Lib::Array where Element == Coin::func total() -> Int @ \(file)"
    }

    /// A file extending `Array` of a `Coin` it imports with `members`. The
    /// files of a module can each import another module's `Coin`, and their
    /// keys don't say which; the text here is the same for every file.
    static func coins(_ members: String) -> String {
        "import struct Mint.Coin\nextension Array where Element == Coin {\n\(members)\n}\n"
    }

    /// The member two files share, returning `value`.
    static func total(value: Int) -> String {
        coins("    func total() -> Int {\n        let first = \(value)\n        return first + count\n    }")
    }

    /// The history of `family` in `history`, by its whole id.
    static func family(_ id: String, in history: HistoryReport) throws -> FamilyHistory {
        try #require(history.families.first { $0.family == id }, "no family \(id)")
    }

    /// `day` as history writes it.
    static func date(_ day: Int) -> String {
        HistoryCollector.date(HistoryRepository.dayZero + day * HistoryCollector.day)
    }

    /// The history of a repository that `build` commits to.
    static func history(_ build: (HistoryRepository) throws -> Void) throws -> HistoryReport {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try build(repository)
        return try repository.history()
    }

    @Test("two identical functions fixed together have the changes and fixes of an ordinary one")
    func fixedTogether() throws {
        let history = try Self.history { repository in
            for (day, value, subject) in [(0, 1, "Add the totals"), (5, 2, "Fix the value")] {
                try repository.write([
                    Self.bag: Self.total(value: value),
                    Self.till: Self.total(value: value),
                    "Sources/Lib/Plain.swift": "func plain() -> Int {\n    \(value)\n}\n"
                ])
                try repository.commit(subject, day: day)
            }
        }

        let plain = try Self.family("Lib::func plain() -> Int", in: history)
        #expect(plain.changes == 2)
        #expect(plain.fixes == 1)
        for file in [Self.bag, Self.till] {
            let total = try Self.family(Self.total(file), in: history)
            #expect(total.file == file)
            #expect(total.changes == plain.changes)
            #expect(total.fixes == plain.fixes)
            #expect(total.firstSeen == Self.date(0))
            #expect(total.lastChanged == Self.date(5))
            #expect(total.tracedBy == .key)
            #expect(total.changedBy == plain.changedBy)
        }
        #expect(history.warnings.isEmpty)
    }

    @Test("a commit that changes one of the two counts for that one alone, whether or not it touches both files")
    func changedApart() throws {
        let history = try Self.history { repository in
            try repository.write([Self.bag: Self.total(value: 1), Self.till: Self.total(value: 1)])
            try repository.commit("Add the totals", day: 0)
            try repository.write([Self.bag: Self.total(value: 2)])
            try repository.commit("Fix the bag", day: 1)
            try repository.write([Self.bag: Self.total(value: 3), Self.till: "// A till.\n" + Self.total(value: 1)])
            try repository.commit("Fix the bag again", day: 2)
        }

        let bag = try Self.family(Self.total(Self.bag), in: history)
        let till = try Self.family(Self.total(Self.till), in: history)

        #expect(bag.allChanges == 3)
        #expect(bag.fixes == 2)
        #expect(till.allChanges == 1)
        #expect(till.fixes == 0)
        #expect(bag.tracedBy == .key)
        #expect(till.tracedBy == .key)
    }

    @Test("a change to a function nested in one of the two counts for that one alone")
    func nestedFunctions() throws {
        let nested = { (value: Int) in
            Self.coins(
                "    func total() -> Int {\n        func inner() -> Int { \(value) }\n        return inner()\n    }"
            )
        }
        let history = try Self.history { repository in
            try repository.write([Self.bag: nested(1), Self.till: nested(1)])
            try repository.commit("Add the totals", day: 0)
            try repository.write([Self.bag: "// A bag.\n" + nested(1), Self.till: nested(2)])
            try repository.commit("Fix the till", day: 1)
        }

        #expect(try Self.family(Self.total(Self.bag), in: history).allChanges == 1)
        #expect(try Self.family(Self.total(Self.till), in: history).allChanges == 2)
    }

    @Test("a computed property two files share keeps its history, its accessors together")
    func properties() throws {
        let property = { (value: Int) in
            Self.coins("    var worth: Int {\n        get { \(value) }\n        set { _ = newValue }\n    }")
        }
        let history = try Self.history { repository in
            for (day, value) in [(0, 1), (3, 2)] {
                try repository.write([Self.bag: property(value), Self.till: property(value)])
                try repository.commit("Fix the worth", day: day)
            }
        }

        #expect(history.families.count == 2)
        for family in history.families {
            #expect(family.family == "Lib::Array where Element == Coin::var worth: Int @ \(family.file)")
            #expect(family.allChanges == 2)
            #expect(family.tracedBy == .key)
        }
    }

    @Test("a second function that takes the key later starts its own history, and the first keeps its own")
    func secondAddedLater() throws {
        let history = try Self.history { repository in
            try repository.write([Self.bag: Self.total(value: 1)])
            try repository.commit("Add the bag", day: 0)
            try repository.write([Self.bag: Self.total(value: 2), Self.till: Self.total(value: 2)])
            try repository.commit("Add the till", day: 4)
        }

        let bag = try Self.family(Self.total(Self.bag), in: history)
        let till = try Self.family(Self.total(Self.till), in: history)

        #expect(bag.allChanges == 2)
        #expect(bag.firstSeen == Self.date(0))
        #expect(bag.tracedBy == .key)
        #expect(till.allChanges == 1)
        #expect(till.firstSeen == Self.date(4))
    }

    @Test("a function whose key was shared until the other was deleted keeps the history from before")
    func otherDeleted() throws {
        let history = try Self.history { repository in
            try repository.write([Self.bag: Self.total(value: 1), Self.till: Self.total(value: 1)])
            try repository.commit("Add the totals", day: 0)
            try repository.write([Self.bag: Self.total(value: 2)])
            try repository.git(["rm", "-q", Self.till])
            try repository.commit("Drop the till", day: 6)
        }

        let bag = try Self.family("Lib::Array where Element == Coin::func total() -> Int", in: history)

        #expect(history.families.count == 1)
        #expect(bag.allChanges == 2)
        #expect(bag.firstSeen == Self.date(0))
        #expect(bag.tracedBy == .key)
    }

    @Test("both files moved in one commit keep each function's own history", arguments: [
        ("Sources/Lib/Money", TracedBy.key), ("Sources/Bank", TracedBy.moduleMovedKey)
    ])
    func movedTogether(folder: String, tracedBy: TracedBy) throws {
        let history = try Self.history { repository in
            try repository.write([
                Self.bag: Self.total(value: 1),
                Self.till: Self.total(value: 1) + "// The till's own line, so git tells the files apart.\n",
                "Sources/Lib/Keep.swift": "func keep() {}\n",
                "Sources/Bank/Keep.swift": "func keep() {}\n"
            ])
            try repository.commit("Add the totals", day: 0)
            try repository.write([Self.bag: Self.total(value: 2)])
            try repository.commit("Fix the bag", day: 1)
            try repository.write([Self.bag: Self.total(value: 1)])
            try repository.commit("Fix the bag again", day: 2)
            try repository.move(Self.bag, to: "\(folder)/Bag.swift")
            try repository.move(Self.till, to: "\(folder)/Till.swift")
            try repository.commit("Move the money", day: 3)
        }

        let families = history.families.filter { $0.family.contains("func total()") }
        #expect(families.map(\.file) == ["\(folder)/Bag.swift", "\(folder)/Till.swift"])
        #expect(families.map(\.allChanges) == [3, 1])
        #expect(families.map(\.firstSeen) == [Self.date(0), Self.date(0)])
        #expect(families.allSatisfy { $0.tracedBy == tracedBy })
    }

    @Test("one of the two moved to a new file, while the other is edited, keeps its history")
    func movedApart() throws {
        let purse = "Sources/Lib/Purse.swift"
        let history = try Self.history { repository in
            try repository.write([Self.bag: Self.total(value: 1), Self.till: Self.total(value: 1)])
            try repository.commit("Add the totals", day: 0)
            // Too much is new for git to call it a rename.
            try repository.git(["rm", "-q", Self.bag])
            let padding = (0..<40).map { "// Line \($0) of the purse's notes.\n" }.joined()
            try repository.write([purse: padding + Self.total(value: 1), Self.till: Self.total(value: 2)])
            try repository.commit("Fix the till and move the bag", day: 1)
        }

        let moved = try Self.family(Self.total(purse), in: history)
        #expect(moved.allChanges == 1)
        #expect(moved.firstSeen == Self.date(0))
        #expect(moved.tracedBy == .key)
        #expect(try Self.family(Self.total(Self.till), in: history).allChanges == 2)
    }
}
