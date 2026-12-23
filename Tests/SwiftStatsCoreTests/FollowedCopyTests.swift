//
//  FollowedCopyTests.swift
//  SwiftStatsCoreTests
//
//  Following a copy into a later version of its function (PRD §8,
//  divergent clones).
//

@testable import SwiftStatsCore
import Testing

@Suite("Followed copy")
struct FollowedCopyTests {
    /// What the last step of lining up two versions was.
    enum Step {
        /// A token that is gone.
        case gone
        /// A new token.
        case new
        /// Two tokens lined up, or none yet.
        case paired
    }

    /// Every list of up to `length` of `letters`.
    static func lists(_ letters: [String], upTo length: Int) -> [[String]] {
        var all: [[String]] = [[]]
        var last: [[String]] = [[]]
        for _ in 0..<length {
            last = last.flatMap { list in letters.map { list + [$0] } }
            all += last
        }
        return all
    }

    /// The least that lining up `function` from `index` on with `later`
    /// costs after `step`, and less how many of the copy's tokens that
    /// keeps, the most for that cost.
    static func best(
        _ copy: ClosedRange<Int>,
        _ function: [String],
        _ later: ArraySlice<String>,
        from index: Int,
        after step: Step
    ) -> [Int] {
        guard index < function.count || later.isEmpty == false else {
            return [0, 0]
        }
        var ways: [[Int]] = []
        if index < function.count {
            let rest = best(copy, function, later, from: index + 1, after: .gone)
            ways.append([rest[0] + 2 + (step == .gone ? 0 : copy.contains(index) ? 2 : 1), rest[1]])
        }
        if later.isEmpty == false {
            let inside = index > copy.lowerBound && index <= copy.upperBound
            let rest = best(copy, function, later.dropFirst(), from: index, after: .new)
            ways.append([rest[0] + 2 + (step == .new ? 0 : inside ? 2 : 1), rest[1]])
        }
        if index < function.count, let other = later.first {
            let same = function[index] == other
            let rest = best(copy, function, later.dropFirst(), from: index + 1, after: .paired)
            ways.append([rest[0] + (same ? 0 : 3), rest[1] - (same && copy.contains(index) ? 1 : 0)])
        }
        return ways.min { $0.lexicographicallyPrecedes($1) } ?? []
    }

    /// The tokens of `text`, separated by spaces.
    static func tokens(_ text: String) -> [String] {
        text.split(separator: " ").map(String.init)
    }

    /// The copy in brackets in `function`, followed into `later`.
    static func followed(_ function: String, into later: String) throws -> String {
        let marked = tokens(function)
        let start = try #require(marked.firstIndex(of: "["))
        let end = try #require(marked.firstIndex(of: "]"))
        let plain = marked.filter { $0 != "[" && $0 != "]" }
        return FollowedCopy(start...(end - 2), of: plain, in: tokens(later)).tokens.joined(separator: " ")
    }

    @Test("as many of the copy's tokens are kept as the cheapest way to line the versions up allows")
    func everyShortList() {
        for function in Self.lists(["a", "b"], upTo: 4) where function.isEmpty == false {
            for later in Self.lists(["a", "b", "c"], upTo: 3) {
                for start in function.indices {
                    for end in start..<function.count {
                        let best = Self.best(start...end, function, later[...], from: 0, after: .paired)
                        let copy = FollowedCopy(start...end, of: function, in: later)
                        #expect(copy.kept == -best[1], "\(function) \(start)...\(end) in \(later)")
                    }
                }
            }
        }
    }

    @Test("a copy is where the code around it says, whatever was put in it, taken from it or is like it")
    func places() throws {
        // A long statement put before the copy's last.
        #expect(try Self.followed("x [ a b ; s ( n ) ] y", into: "x a b ; log ( m , o , n ) ; s ( n ) y")
            == "a b ; log ( m , o , n ) ; s ( n )")
        // The copy's last statement gone.
        #expect(try Self.followed("x [ a b ; f ( ) ] return t", into: "x a b return t") == "a b")
        // A block like it before it.
        #expect(try Self.followed("for l { a } [ for r { a } ] y", into: "for l { a } for o { a } y") == "for o { a }")
        // A statement before the copy that starts as it does.
        #expect(try Self.followed("x [ let a = b ] y", into: "x let c = d let a = e y") == "let a = e")
        // One after it that ends as it does.
        #expect(try Self.followed("x [ a ( b ) ] y", into: "x a ( c ) d ( e ) y") == "a ( c )")
        // Two places it could be: the first.
        #expect(try Self.followed("[ a a ]", into: "b a b") == "a b")
        // Nothing left.
        #expect(try Self.followed("[ a b ]", into: "").isEmpty)
    }
}
