import Foundation
@testable import SwiftStatsCore
import Testing

/// Shared keys that uncommitted code makes or breaks, and keys only partly
/// or only seemingly shared.
extension HistorySharedKeyTests {
    @Test("an uncommitted function that takes a committed one's key leaves it its history")
    func uncommittedSecond() throws {
        let history = try Self.history { repository in
            try repository.write([Self.bag: Self.total(value: 1)])
            try repository.commit("Add the bag", day: 0)
            try repository.write([Self.bag: Self.total(value: 2)])
            try repository.commit("Fix the bag", day: 1)
            try repository.write([Self.bag: Self.total(value: 3), Self.till: Self.total(value: 3)])
        }

        let bag = try Self.family(Self.total(Self.bag), in: history)
        let till = try Self.family(Self.total(Self.till), in: history)

        #expect(bag.allChanges == 2)
        #expect(bag.fixes == 1)
        #expect(bag.tracedBy == .key)
        #expect(till.allChanges == nil)
        #expect(till.tracedBy == .uncommitted)
    }

    @Test("a function made private in uncommitted code is still linked by its key apart from the file")
    func uncommittedPrivate() throws {
        let history = try Self.history { repository in
            try repository.write([Self.bag: "func total() -> Int {\n    1\n}\n"])
            try repository.commit("Add the bag", day: 0)
            try repository.write([Self.bag: "private func total() -> Int {\n    1\n}\n"])
        }

        #expect(try Self.family("Lib::func total() -> Int @ \(Self.bag)", in: history).tracedBy == .fileScopedKey)
    }

    @Test("a key shared within a file and across files gives each function its own history")
    func sharedWithinAndAcross() throws {
        // Two copies on lines 3 and 7: code the compiler rejects, which a scan reads all the same.
        let twice = { (first: Int, second: Int) in
            let copies = [first, second].map { value in
                "    func total() -> Int {\n        let first = \(value)\n        return first + count\n    }"
            }
            return Self.coins(copies.joined(separator: "\n"))
        }
        let history = try Self.history { repository in
            try repository.write([Self.bag: twice(1, 1), Self.till: Self.total(value: 1)])
            try repository.commit("Add the totals", day: 0)
            try repository.write([Self.bag: twice(1, 2), Self.till: Self.total(value: 2)])
            try repository.commit("Fix two of them", day: 1)
        }

        #expect(try Self.family(Self.total(Self.bag) + ":3", in: history).allChanges == 1)
        #expect(try Self.family(Self.total(Self.bag) + ":7", in: history).allChanges == 2)
        #expect(try Self.family(Self.total(Self.till), in: history).allChanges == 2)
        #expect(history.families.allSatisfy { $0.tracedBy == .key })
    }

    @Test("functions that share a key and change together are a coupled pair, each under the scan's key")
    func coupledPair() throws {
        let history = try Self.history { repository in
            for value in 1...3 {
                try repository.write([Self.bag: Self.total(value: value), Self.till: Self.total(value: value)])
                try repository.commit("Set the totals to \(value)", day: value)
            }
        }

        let pair = try #require(history.coupling.first)
        #expect(history.coupling.count == 1)
        #expect(pair.familyA == Self.total(Self.bag))
        #expect(pair.familyB == Self.total(Self.till))
        #expect(pair.support == 3)
        #expect(pair.changesA == 3)
        #expect(pair.changesB == 3)
    }

    @Test("a function moved to a target that has one of the same key doesn't take that one's history")
    func sameKeyInTheOtherTarget() throws {
        let helpers = "Sources/Bank/Helpers.swift"
        let clamp = { (limit: Int, extra: String) in
            "func clamp(_ value: Int) -> Int {\n    let limit = \(limit)\n    let low = 0\n    let high = limit * 2\n"
                + "    print(low)\n    print(high)\n\(extra)    return min(max(value, low), high)\n}\n"
        }
        let history = try Self.history { repository in
            try repository.write([
                Self.bag: "func parse() {}\n" + clamp(1, ""),
                helpers: clamp(3, "    print(limit)\n"),
                "Sources/Bank/Keep.swift": "func keep() {}\n"
            ])
            try repository.commit("Add the clamps", day: 0)
            try repository.write([Self.bag: "func parse() {}\n" + clamp(2, "")])
            try repository.commit("Fix the clamp", day: 1)
            // Git takes the new file for Bank's, renamed and edited, but the body is Lib's own.
            try repository.write([Self.bag: "func parse() {}\n", Self.till: clamp(2, "")])
            try repository.git(["rm", "-q", helpers])
            try repository.commit("Give the clamp its own file", day: 2)
        }

        let moved = try Self.family("Lib::func clamp(_: Int) -> Int", in: history)
        #expect(moved.allChanges == 2)
        #expect(moved.fixes == 1)
        #expect(moved.tracedBy == .bodyHash)
    }

    @Test("a property that shares only its getter's key has its history on both of its parts, and isn't its own pair")
    func partlySharedProperty() throws {
        let history = try Self.history { repository in
            for value in 1...4 {
                let accessors = "        get { 1 }\n        set { _ = newValue + \(value) }"
                try repository.write([
                    Self.bag: Self.coins("    var worth: Int {\n\(accessors)\n    }"),
                    Self.till: Self.coins("    var worth: Int { 1 }")
                ])
                try repository.commit("Fix the setter", day: value)
            }
        }

        let worth = "Lib::Array where Element == Coin::var worth: Int"
        #expect(try Self.family(worth, in: history).allChanges == 4)
        #expect(try Self.family(worth + " @ \(Self.bag)", in: history).allChanges == 4)
        #expect(try Self.family(worth + " @ \(Self.till)", in: history).allChanges == 1)
        #expect(history.coupling.isEmpty)
    }

    @Test("functions that start or stop sharing a key as uncommitted code changes private keep theirs", arguments: [
        ("private ", ""), ("", "private ")
    ])
    func uncommittedAccess(before: String, after: String) throws {
        let total = { (access: String, value: Int) in
            Self.coins("    \(access)func total() -> Int {\n        \(value)\n    }")
        }
        let history = try Self.history { repository in
            for (day, value) in [(0, 1), (1, 2)] {
                try repository.write([Self.bag: total(before, value), Self.till: total(before, value)])
                try repository.commit("Fix the value", day: day)
            }
            try repository.write([Self.bag: total(after, 3), Self.till: total(after, 3)])
        }

        for file in [Self.bag, Self.till] {
            let family = try Self.family(Self.total(file), in: history)
            #expect(family.allChanges == 2)
            #expect(family.tracedBy == .fileScopedKey)
        }
    }

    @Test("both parts of a property that comes to share its getter's key in uncommitted code have its history")
    func uncommittedPartlyShared() throws {
        let worth = { (access: String, value: Int) in
            [
                Self.bag: Self.coins(
                    "    \(access)var worth: Int {\n        get { \(value) }\n        set { _ = newValue }\n    }"
                ),
                Self.till: Self.coins("    \(access)var worth: Int { \(value) }")
            ]
        }
        let history = try Self.history { repository in
            for day in 0...1 {
                try repository.write(worth("private ", day))
                try repository.commit("Fix the worth", day: day)
            }
            try repository.write(worth("", 1))
        }

        #expect(history.families.count == 3)
        for family in history.families {
            #expect(family.allChanges == 2)
            #expect(family.tracedBy == .fileScopedKey)
        }
    }
}
