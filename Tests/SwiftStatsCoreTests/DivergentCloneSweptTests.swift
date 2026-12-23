//
//  DivergentCloneSweptTests.swift
//  SwiftStatsCoreTests
//
//  Divergent clones (PRD §8) when a sweep edited a copy and another commit
//  changed its function too (issue 38): the copy is followed through the
//  sweep, so a fix to it still counts and an edit beside it still doesn't.
//  On git fixtures where a commit of more than one Swift file is a sweep.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Divergent clones a sweep edited")
struct DivergentCloneSweptTests {
    /// The file holding the hosts.
    static let file = "Sources/Lib/Hosts.swift"
    /// The files of the private functions of one name.
    static let twins = ["Sources/Lib/One.swift", "Sources/Lib/Two.swift"]

    /// A file that changes with `day`, so that a commit of it and another
    /// is a sweep.
    static func other(_ day: Int) -> [String: String] {
        ["Sources/Lib/Other.swift": "func other() -> Int {\n    \(day)\n}\n"]
    }

    /// Two functions that each hold the statements `first` and `second`
    /// after one of their own, and then return `result`.
    static func hosts(_ first: [String], _ second: [String], returning result: String) -> String {
        let host = { (name: String, own: String, copy: [String], result: String) in
            "func \(name)(_ key: String) -> Int {\n    \(own)\n"
                + copy.map { "    \($0)\n" }.joined() + "    return \(result)\n}\n"
        }
        return host("first", "let one = 1", first, result) + host("second", "print(2)", second, "old")
    }

    /// The functions with a changed copy, class by class, after `commits`
    /// follow `start`, whose copies of a sequence are at `spans`.
    static func changed(
        _ start: [String: String],
        spans: [(path: String, lines: ClosedRange<Int>)],
        after commits: [[String: String]]
    ) throws -> [[String]] {
        try changed(start, spans: spans, after: commits, run: "--sequence")
    }

    /// The same for copies that `run` reports.
    static func changed(
        _ start: [String: String],
        spans: [(path: String, lines: ClosedRange<Int>)],
        after commits: [[String: String]],
        run: String
    ) throws -> [[String]] {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let files = start.merging([".swiftstats.yml": "history:\n  bulk_files: 1\n"]) { first, _ in first }
        try repository.commit(files.merging(other(0)) { first, _ in first }, "Add code", day: 0)
        try repository.report([FakeClone(run: run, mass: 30, spans: spans)])
        try repository.scan()
        for (index, commit) in commits.enumerated() {
            try repository.commit(commit, "Commit \(index + 1)", day: index + 1)
        }
        let signal = try repository.signal(.divergentClones, id: try repository.scan())
        #expect(signal.candidates == 1)
        return signal.items.map { item in item.clone?.divergence?.changed.map(\.family) ?? [] }
    }

    @Test("a fix to a copy that a sweep put a longer statement in, or took one from, lists it")
    func fixAfterStatements() throws {
        let copy = ["let old = read(key)", "let new = merge(old, key)", "save(new)"]
        let spans = [(path: Self.file, lines: 3...5), (path: Self.file, lines: 10...12)]
        let logged = [copy[0], copy[1], "log(\"merged\", old, new)"]
        let swept = [Self.file: Self.hosts(logged + [copy[2]], copy, returning: "old")]
        let sweep = swept.merging(Self.other(1)) { first, _ in first }
        let fix = [Self.file: Self.hosts(logged + ["save(new, for: key)"], copy, returning: "old")]
        let around = [Self.file: Self.hosts(logged + [copy[2]], copy, returning: "new")]
        let start = [Self.file: Self.hosts(copy, copy, returning: "old")]

        #expect(try Self.changed(start, spans: spans, after: [sweep, fix])
            == [["Lib::func first(_: String) -> Int"]])
        #expect(try Self.changed(start, spans: spans, after: [sweep, around]).isEmpty)

        let shorter = Array(copy.dropLast())
        let cut = [Self.file: Self.hosts(shorter, copy, returning: "old")].merging(Self.other(1)) { first, _ in first }
        let afterCut = [Self.file: Self.hosts(shorter, copy, returning: "new")]
        #expect(try Self.changed(start, spans: spans, after: [cut, afterCut]).isEmpty)
    }

    @Test("private functions of one name are told apart by their files")
    func privateTwins() throws {
        let source = { (total: Int, term: String) in
            """
            private func total(_ values: [Int]) -> Int {
                var total = \(total)
                for value in values {
                    total += \(term)
                }
                return total
            }

            """
        }
        let start = [Self.twins[0]: source(0, "value * 2"), Self.twins[1]: source(9, "value * 2")]
        let sweep = [Self.twins[0]: source(0, "value.doubled"), Self.twins[1]: source(9, "value.doubled")]
        let spans = Self.twins.map { (path: $0, lines: 3...5) }
        let fixes = [
            [Self.twins[0]: source(0, "value.tripled"), Self.twins[1]: source(8, "value.doubled")],
            [Self.twins[0]: source(1, "value.doubled"), Self.twins[1]: source(9, "value.tripled")]
        ]
        // So that a commit of both files alone isn't a sweep.
        let settings = [".swiftstats.yml": "history:\n  bulk_files: 2\n"]
        let both = sweep.merging(Self.other(1)) { first, _ in first }

        for (index, fix) in fixes.enumerated() {
            #expect(try Self.changed(start.merging(settings) { first, _ in first }, spans: spans, after: [both, fix])
                == [["Lib::func total(_: [Int]) -> Int @ \(Self.twins[index])"]])
        }
    }

    @Test("a fix to the second of two like loops, after a sweep renamed what it reads, lists it")
    func likeLoops() throws {
        let loop = { (list: String, term: String) in
            "    for value in \(list) {\n        total += \(term)\n    }\n"
        }
        let source = { (list: String, term: String) in
            "func both(_ left: [Int], _ \(list): [Int]) -> Int {\n    var total = 0\n"
                + loop("left", "value * 2") + loop(list, term) + "    return total\n}\n"
                + "func once(_ right: [Int]) -> Int {\n    var total = 1\n"
                + loop("right", "value * 2") + "    return total\n}\n"
        }
        let sweep = [Self.file: source("others", "value * 2")].merging(Self.other(1)) { first, _ in first }
        let changed = try Self.changed(
            [Self.file: source("right", "value * 2")],
            spans: [(Self.file, 6...8), (Self.file, 13...15)],
            after: [sweep, [Self.file: source("others", "value * 3")]]
        )

        #expect(changed == [["Lib::func both(_: [Int], _: [Int]) -> Int"]])
    }

    @Test("a copy that is a whole function counts as edited when a commit that isn't a sweep edited its code")
    func wholeFunctions() throws {
        let source = { (access: String, term: String) in
            """
            \(access)struct Box {
                func sum(_ value: Int) -> Int {
                    let next = \(term)
                    return next
                }
            }
            struct Bag {
                func sum(_ value: Int) -> Int {
                    let next = value * 2
                    return next
                }
            }

            """
        }
        let start = [Self.file: source("private ", "value * 2")]
        let sweep = [Self.file: source("private ", "value.doubled")].merging(Self.other(1)) { first, _ in first }
        let spans = [(path: Self.file, lines: 2...5), (path: Self.file, lines: 8...11)]
        // Making the type internal changes the method's key, not its code.
        let opened = [sweep, [Self.file: source("", "value.doubled")]]
        let fixed = [sweep, [Self.file: source("private ", "value.tripled")]]

        #expect(try Self.changed(start, spans: spans, after: opened, run: "default").isEmpty)
        #expect(try Self.changed(start, spans: spans, after: fixed, run: "default")
            == [["Lib::Box::func sum(_: Int) -> Int @ \(Self.file)"]])
    }

    @Test("a copy that starts partway along a line isn't edited by a change earlier on that line")
    func startsPartwayAlong() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let source = { (limit: Int, factor: Int) in
            """
            func one(_ values: [Int]) -> Int {
                log(\(limit)); let all = values.map { value in
                    value * \(factor)
                }
                return all.count
            }

            func two(_ values: [Int]) -> Int {
                log(5); let all = values.map { value in
                    value * 2
                }
                return all.count
            }

            """
        }
        var clone = FakeClone(run: "--sequence", mass: 30, spans: [(Self.file, 2...4), (Self.file, 9...11)])
        clone.startColumn = "    log(1); ".count + 1
        try repository.commit([Self.file: source(1, 2)], "Add hosts", day: 0)
        try repository.report([clone])
        try repository.scan()
        try repository.commit([Self.file: source(3, 2)], "Edit before the copy", day: 1)
        let before = try repository.signal(.divergentClones, id: try repository.scan())
        try repository.commit([Self.file: source(3, 4)], "Edit the copy", day: 2)
        let inside = try repository.signal(.divergentClones, id: try repository.scan())

        #expect(before.candidates == 1)
        #expect(before.items.isEmpty)
        #expect(inside.items.map(\.subject) == ["Lib::func two(_: [Int]) -> Int"])
    }

    @Test("a whole function edited and then put back elsewhere in its file lists nothing")
    func wholeFunctionPutBack() throws {
        let function = { (name: String, more: Int) in
            "func \(name)(_ value: Int) -> Int {\n    let next = value + \(more)\n    return next * 2\n}\n"
        }
        let rest = function("two", 1) + "func tail() -> String {\n    let text = \"tail\"\n    return text\n}\n"
        let changed = { (commits: [String]) in
            try Self.changed(
                [Self.file: function("one", 1) + rest],
                spans: [(Self.file, 1...4), (Self.file, 5...8)],
                after: commits.map { [Self.file: $0] },
                run: "default"
            )
        }

        #expect(try changed([function("one", 5) + rest]) == [["Lib::func one(_: Int) -> Int"]])
        #expect(try changed([function("one", 5) + rest, rest + function("one", 1)]).isEmpty)
    }
}
