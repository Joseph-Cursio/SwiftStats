//
//  DivergentCloneSlotTests.swift
//  SwiftStatsCoreTests
//
//  Which functions of near-miss copies divergent clones (PRD §8) sets
//  against each other (issue 38): those of one signature that are alike.
//  A visitor's `visit(_:)` can do something else in each of two types that
//  are close as wholes.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Divergent clones paired by signature")
struct DivergentCloneSlotTests {
    /// The file holding the types.
    static let file = "Sources/Lib/Rules.swift"
    /// A `finish()` that sums and prints.
    static let summing = """
        func finish() {
            var total = 0
            for value in values {
                total += value * 2
            }
            print(total)
        }
    """
    /// The same, with other names and one more line.
    static let countingUp = """
        func finish() {
            var count = 1
            for entry in entries {
                count += entry * 3
            }
            log(count)
            print(count)
        }
    """
    /// A `finish()` that does something else.
    static let unrelated = """
        func finish() {
            guard let last = stack.popLast(), last.isOpen else { return }
            switch last.kind {
            case .left: open.removeAll { $0.name == last.name }
            case .right: close(last, at: .now)
            }
        }
    """
    /// A method every type holds as it is.
    static let shared = """
        func start(_ value: Int) -> Int {
            let next = value + 1
            return next
        }
    """

    /// A type for each of `finishes`, holding it and the shared method, and
    /// the lines each type is on.
    static func types(_ finishes: [String]) -> (source: String, spans: [(path: String, lines: ClosedRange<Int>)]) {
        var source = ""
        var spans: [(path: String, lines: ClosedRange<Int>)] = []
        for (index, finish) in finishes.enumerated() {
            let type = "struct Rule\(index) {\n\(shared)\n\n\(finish)\n}\n"
            let start = source.components(separatedBy: "\n").count
            spans.append((file, start...(start + type.components(separatedBy: "\n").count - 2)))
            source += type + "\n"
        }
        return (source, spans)
    }

    /// The signal once the first type's `finish()` was edited, for types
    /// with `finishes` reported as one near miss.
    static func signal(_ finishes: [String], editing old: String, to new: String) throws -> SignalResult {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let (source, spans) = types(finishes)
        try repository.commit([file: source], "Add rules", day: 0)
        try repository.report([FakeClone(run: "--type3", mass: 90, spans: spans)])
        try repository.scan()
        let range = try #require(source.range(of: old))
        try repository.commit([file: source.replacingCharacters(in: range, with: new)], "Fix a rule", day: 1)
        return try repository.signal(.divergentClones, id: try repository.scan())
    }

    /// The slots of one function per body, one copy each, paired by signature.
    static func slots(_ bodies: [String]) throws -> [[CopyUnit?]] {
        var code: [String: FileCode] = [:]
        var copies: [[CopyUnit]] = []
        for (index, body) in bodies.enumerated() {
            let name = "File\(index).swift"
            let source = "struct Type\(index) {\n    func same() { \(body) }\n    func only\(index)() {}\n}\n"
            let parsed: FileCode = try #require(CodeFixture.code(source, file: name))
            code[name] = parsed
            copies.append(CodeFixture.families(source, file: name).map { family in
                CopyUnit(unit: CodeFixture.whole(family), family: family, commits: [], swept: false, changed: false)
            })
        }
        return CloneSlots.slots(.nearMiss, copies: copies, code: CopyCode(earlier: code, now: [:], between: [:]))
    }

    @Test("methods of one signature in near-miss types are set against each other only when they are alike")
    func alikeOrNot() throws {
        let apart = try Self.signal([Self.summing, Self.unrelated], editing: "value * 2", to: "value * 4")
        let alike = try Self.signal([Self.summing, Self.countingUp], editing: "value * 2", to: "value * 4")

        #expect(apart.candidates == 1)
        #expect(apart.items.isEmpty)
        #expect(alike.items.map(\.subject) == ["Lib::Rule1::func finish()"])
    }

    @Test("types in two files, whose methods of one signature aren't alike, list nothing")
    func twoFiles() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let other = "Sources/Lib/Second.swift"
        let (one, two) = (Self.types([Self.summing]), Self.types([Self.unrelated]))
        let second = two.source.replacingOccurrences(of: "Rule0", with: "Second")
        try repository.commit([Self.file: one.source, other: second], "Add rules", day: 0)
        let spans = [one.spans[0], (path: other, lines: two.spans[0].lines)]
        try repository.report([FakeClone(run: "--type3", mass: 90, spans: spans)])
        try repository.scan()
        let fixed = one.source.replacingOccurrences(of: "value * 2", with: "value * 4")
        try repository.commit([Self.file: fixed], "Fix a rule", day: 1)
        let signal = try repository.signal(.divergentClones, id: try repository.scan())

        #expect(signal.candidates == 1)
        #expect(signal.items.isEmpty)
    }

    @Test("each diverging slot scores its lines over its own units, one aside")
    func scores() throws {
        let item = { (finishes: [String]) throws -> SignalItem? in
            let repository = try CloneRepository()
            defer { repository.remove() }
            let (source, spans) = Self.types(finishes)
            try repository.commit([Self.file: source], "Add rules", day: 0)
            try repository.report([FakeClone(run: "--type3", mass: 90, spans: spans)])
            try repository.scan()
            var edited = source
            for (old, new) in [("value + 1", "value + 7"), ("value * 2", "value * 4")] {
                edited = edited.replacingCharacters(in: try #require(edited.range(of: old)), with: new)
            }
            try repository.commit([Self.file: edited], "Fix a rule", day: 1)
            return try repository.signal(.divergentClones, id: try repository.scan()).items.first
        }
        let two = try #require(try item([Self.summing, Self.countingUp]))
        let three = try #require(try item([Self.summing, Self.unrelated, Self.countingUp]))

        // `start` is four lines in each type; `finish` seven and eight.
        #expect(two.clone?.lines == 23)
        #expect(two.score == 23)
        // `start` in three types, 12 over 2, and `finish` in two, 15 over 1.
        #expect(three.clone?.lines == 27)
        #expect(three.clone?.copies == 3)
        #expect(three.score == 21)
    }

    @Test("a signature that one of the copies has twice pairs nothing")
    func signatureHeldTwice() {
        let sources = [
            "struct One {\n    func same() { a(1) }\n    struct In {\n        func same() { a(1) }\n    }\n}\n",
            "struct Two {\n    func same() { a(1) }\n    func only() {}\n}\n"
        ]
        let copies = sources.enumerated().map { index, source in
            CodeFixture.families(source, file: "File\(index).swift").map { family in
                CopyUnit(unit: CodeFixture.whole(family), family: family, commits: [], swept: false, changed: false)
            }
        }

        #expect(copies.map(\.count) == [2, 2])
        #expect(CloneSlots.slots(.nearMiss, copies: copies, code: .unread).isEmpty)
    }

    @Test("of three copies, an unalike one is neither counted nor listed")
    func threeCopies() throws {
        let signal = try Self.signal(
            [Self.summing, Self.unrelated, Self.countingUp],
            editing: "value * 2",
            to: "value * 4"
        )

        let item = try #require(signal.items.first)
        #expect(item.subject == "Lib::Rule2::func finish()")
        #expect(item.clone?.copies == 2)
        // Seven lines and eight, over one copy beyond the first.
        #expect(item.clone?.lines == 15)
        #expect(item.score == 15)
        #expect(item.clone?.divergence?.unchanged.map(\.family) == ["Lib::Rule2::func finish()"])
    }

    @Test("a slot's units split into groups, each unit alike to one of its group, if not to all")
    func groups() throws {
        let apart = ["a(b); c(d); e(f)", "a(b); c(d); e(f); if g { h() }", "if g { h() }; for i in j { k() }", "l = m"]
        // The second is alike to both of its neighbours, which aren't alike.
        let start = "if a { b() }; for c in d { e() }"
        let end = "while f { g = h }; switch i { default: j[k] }"
        let joined = [start, "\(start); \(end)", end]
        let held = { (bodies: [String]) in try Self.slots(bodies).map { $0.map { $0 != nil } } }

        #expect(try held(apart) == [
            [true, true, false, false], [false, false, true, false], [false, false, false, true]
        ])
        #expect(try held([start, end]) == [[true, false], [false, true]])
        #expect(try held(joined) == [[true, true, true]])
        #expect(try held([start, end, "\(start); \(end)"]) == [[true, true, true]])
    }
}
