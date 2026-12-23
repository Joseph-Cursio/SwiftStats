import Foundation
@testable import SwiftStatsCore
import Testing

/// Private functions of one name in several files (PRD §7.13): their keys
/// differ only by the file, so when the files move, git's own pairing of
/// them says which function is which.
extension HistorySharedKeyTests {
    /// A file named `name` whose private `helper`, one line long, returns `value`.
    private static func helper(_ name: String, value: Int) -> String {
        helper(name, access: "private ", value: value)
    }

    /// The same with `helper`'s access as `access` writes it. The notes let
    /// git tell the files apart when they move.
    private static func helper(_ name: String, access: String, value: Int) -> String {
        let notes = ["First", "Second", "Third", "Fourth", "Last"].map { "// \($0) note on the \(name).\n" }.joined()
        return notes + "\(access)func helper() -> Int { \(value) }\n"
    }

    /// The histories of the functions named `helper`, by file.
    private static func helpers(in history: HistoryReport) -> [FamilyHistory] {
        history.families.filter { $0.family.contains("func helper()") }
    }

    @Test("private functions of one name keep their own histories when their files move in one commit", arguments: [
        ("Sources/Lib/Money", TracedBy.fileScopedKey), ("Sources/Bank", TracedBy.moduleMovedKey)
    ])
    func privateMovedTogether(folder: String, tracedBy: TracedBy) throws {
        let history = try Self.history { repository in
            try repository.write([
                Self.bag: Self.helper("bags", value: 1),
                Self.till: Self.helper("tills", value: 1),
                "Sources/Bank/Keep.swift": "func keep() {}\n",
                "Sources/Lib/Keep.swift": "func keep() {}\n"
            ])
            try repository.commit("Add the helpers", day: 0)
            try repository.write([Self.bag: Self.helper("bags", value: 2)])
            try repository.commit("Fix the bag", day: 1)
            try repository.write([Self.bag: Self.helper("bags", value: 1)])
            try repository.commit("Fix the bag again", day: 2)
            try repository.move(Self.bag, to: "\(folder)/Bag.swift")
            try repository.move(Self.till, to: "\(folder)/Till.swift")
            try repository.commit("Move the money", day: 3)
        }

        let helpers = Self.helpers(in: history)
        #expect(helpers.map(\.file) == ["\(folder)/Bag.swift", "\(folder)/Till.swift"])
        #expect(helpers.map(\.allChanges) == [3, 1])
        #expect(helpers.map(\.firstSeen) == [Self.date(0), Self.date(0)])
        #expect(helpers.allSatisfy { $0.tracedBy == tracedBy })
    }

    @Test("private functions edited as their files move keep their histories, and the edit counts")
    func privateMovedAndEdited() throws {
        let history = try Self.history { repository in
            try repository.write([
                Self.bag: Self.helper("bags", value: 1), Self.till: Self.helper("tills", value: 1)
            ])
            try repository.commit("Add the helpers", day: 0)
            try repository.move(Self.bag, to: "Sources/Lib/Money/Bag.swift")
            try repository.move(Self.till, to: "Sources/Lib/Money/Till.swift")
            try repository.write(["Sources/Lib/Money/Till.swift": Self.helper("tills", value: 2)])
            try repository.commit("Fix the till and move both", day: 1)
        }

        let helpers = Self.helpers(in: history)
        #expect(helpers.map(\.allChanges) == [1, 2])
        #expect(helpers.map(\.firstSeen) == [Self.date(0), Self.date(0)])
        #expect(helpers.allSatisfy { $0.tracedBy == .fileScopedKey })
    }

    @Test("functions of one name made private in one commit are linked by their key apart from the file")
    func madePrivateTogether() throws {
        let coin = { (access: String) in Self.coins("    \(access)func helper() -> Int { 1 }") }
        let history = try Self.history { repository in
            for (day, access) in ["", "private "].enumerated() {
                try repository.write([Self.bag: coin(access), Self.till: coin(access)])
                try repository.commit("Set the access", day: day)
            }
        }

        let helpers = Self.helpers(in: history)
        #expect(helpers.map(\.allChanges) == [2, 2])
        #expect(helpers.allSatisfy { $0.tracedBy == .fileScopedKey })
    }

    @Test("a function moved to another file is still linked by its key when a private one takes its place")
    func privateLeftBehind() throws {
        let history = try Self.history { repository in
            try repository.write([Self.bag: Self.helper("bags", access: "", value: 1)])
            try repository.commit("Add the helper", day: 0)
            try repository.write([
                Self.bag: Self.helper("bags", value: 2),
                Self.till: Self.helper("tills", access: "", value: 1)
            ])
            try repository.commit("Move the helper", day: 1)
        }

        let moved = try Self.family("Lib::func helper() -> Int", in: history)
        #expect(moved.allChanges == 1)
        #expect(moved.tracedBy == .key)
        #expect(try Self.family("Lib::func helper() -> Int @ \(Self.bag)", in: history).firstSeen == Self.date(1))
    }

    @Test("a private function whose file holds its key twice as it moves is told by its body, not by its file")
    func privateTwiceInOneFile() throws {
        // Code the compiler rejects, which a scan reads all the same. The
        // copies start on lines 7 and 11, so the second's key sorts first.
        let twice = { (words: [String]) in
            let copies = words.map { word in
                "private func helper() -> Int {\n    print(\"\(word)\")\n    return \(word.count)\n}\n"
            }
            return Self.helper("bags", access: "// ", value: 0) + copies.joined()
        }
        let (movedBag, movedTill) = ("Sources/Lib/Money/Bag.swift", "Sources/Lib/Money/Till.swift")
        let history = try Self.history { repository in
            try repository.write([Self.bag: twice(["old"]), Self.till: Self.helper("tills", value: 1)])
            try repository.commit("Add the helpers", day: 0)
            try repository.move(Self.bag, to: movedBag)
            try repository.move(Self.till, to: movedTill)
            try repository.write([movedBag: twice(["old", "newer"])])
            try repository.commit("Move both and add another", day: 1)
            try repository.move(movedBag, to: Self.bag)
            try repository.move(movedTill, to: Self.till)
            try repository.write([Self.bag: twice(["old"])])
            try repository.commit("Move both back and drop it", day: 2)
        }

        let helpers = Self.helpers(in: history)
        #expect(helpers.map(\.allChanges) == [1, 1])
        #expect(helpers.map(\.firstSeen) == [Self.date(0), Self.date(0)])
        #expect(helpers.first?.tracedBy == .bodyHash)
    }
}
