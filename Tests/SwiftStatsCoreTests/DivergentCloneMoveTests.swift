//
//  DivergentCloneMoveTests.swift
//  SwiftStatsCoreTests
//
//  Divergent clones (PRD §8) when a sweep went through a copy and another
//  commit changed the function around it (issue 38): only a non-sweep
//  commit that edited the copy itself makes it a changed one. On git
//  fixtures where a commit of more than one Swift file is a sweep.
//

import Foundation
@testable import SwiftStatsCore
import Testing

@Suite("Divergent clones a sweep went through")
struct DivergentCloneMoveTests {
    /// The file holding the hosts of a cloned loop.
    static let file = DivergentCloneTests.hostsFile
    /// The hosts.
    static let hosts = DivergentCloneTests.hosts
    /// The file `first` moves to.
    static let movedFile = "Sources/Lib/First.swift"
    /// The end of `first`'s loop, and what follows it.
    static let firstLoopEnd = "total += value * 2\n    }\n    return total + base"
    /// A file that a commit changes to be a sweep.
    static let otherFile = "Sources/Lib/Other.swift"

    /// `first` alone, and the hosts without it.
    static var split: (first: String, rest: String) {
        let parts = hosts.components(separatedBy: "\n\nfunc second(")
        return (parts[0] + "\n", "func second(" + parts[1])
    }

    /// The other file as the commit of day `day` leaves it.
    static func other(_ day: Int) -> [String: String] {
        [otherFile: "func other() -> Int {\n    \(day)\n}\n"]
    }

    /// A repository whose first commit holds the hosts, scanned, with the
    /// loops of `first` and `second` reported as copies.
    static func repository() throws -> CloneRepository {
        let repository = try CloneRepository()
        let files = [file: hosts, ".swiftstats.yml": "history:\n  bulk_files: 1\n"]
        try repository.commit(files.merging(other(0)) { first, _ in first }, "Add hosts", day: 0)
        try repository.report([DivergentCloneTests.loops(["first", "second"])])
        try repository.scan()
        return repository
    }

    /// The names of the functions with a changed copy, class by class, once
    /// `commits` are made in turn after the first.
    static func changed(after commits: [[String: String]]) throws -> [[String]] {
        let repository = try repository()
        defer { repository.remove() }
        for (index, files) in commits.enumerated() {
            try repository.commit(files, "Commit \(index + 1)", day: index + 1)
        }
        let signal = try repository.signal(.divergentClones, id: try repository.scan())
        #expect(signal.leftOut == nil)
        #expect(signal.candidates == 1)
        return signal.items.map { item in item.clone?.divergence?.changed.map(\.family) ?? [] }
    }

    @Test("a sweep moving a copy to its own file, and a commit editing around the copy, list nothing")
    func movedCopy() throws {
        let (first, rest) = Self.split
        let moved = [Self.movedFile: first, Self.file: rest]
        let around = first.replacingOccurrences(of: "values.count", with: "values.count + 1")
        let inside = first.replacingOccurrences(of: "value * 2", with: "value * 3")

        #expect(try Self.changed(after: [moved, [Self.movedFile: around]]).isEmpty)
        #expect(try Self.changed(after: [moved, [Self.movedFile: inside]]) == [["Lib::func first(_: [Int]) -> Int"]])
    }

    @Test("a copy moved, reordered, reindented or given a comment by the commit that edits around it lists nothing")
    func movedByTheSameCommit() throws {
        let (first, rest) = Self.split
        let around = first.replacingOccurrences(of: "values.count", with: "values.count + 1")
        let commented = around.replacingOccurrences(of: "        total", with: "        // Twice.\n            total")

        #expect(try Self.changed(after: [[Self.file: rest + "\n" + around]]).isEmpty)
        #expect(try Self.changed(after: [[Self.file: rest + "\n" + commented]]).isEmpty)
    }

    @Test("a copy whose file is moved without a commit is read where the commit has it")
    func uncommittedMove() throws {
        let (first, rest) = Self.split
        for edit in ["values.count", "value * 2"] {
            let repository = try Self.repository()
            defer { repository.remove() }
            let edited = first.replacingOccurrences(of: edit, with: "\(edit) + 1")
            try repository.commit([Self.file: rest + "\n" + edited], "Edit first", day: 1)
            try repository.repository.move(Self.file, to: Self.movedFile)

            let signal = try repository.signal(.divergentClones, id: try repository.scan())
            #expect(signal.candidates == 1)
            #expect(signal.items.isEmpty == (edit == "values.count"))
        }
    }

    @Test("a sweep editing a copy, and a commit editing around it, list nothing, whichever is first")
    func sweptCopy() throws {
        let swept = Self.hosts.replacingOccurrences(of: Self.firstLoopEnd, with: Self.firstLoopEnd
            .replacingOccurrences(of: "value * 2", with: "value.doubled"))
        let around = { (text: String) in text.replacingOccurrences(of: "values.count", with: "values.count + 1") }
        let sweep = [Self.file: swept].merging(Self.other(1)) { first, _ in first }
        let lateSweep = [Self.file: around(swept)].merging(Self.other(2)) { first, _ in first }

        #expect(swept != Self.hosts)
        #expect(try Self.changed(after: [sweep, [Self.file: around(swept)]]).isEmpty)
        #expect(try Self.changed(after: [[Self.file: around(Self.hosts)], lateSweep]).isEmpty)
    }

    @Test("a sweep that moves a copy to another file and edits it, and a commit editing around it, list nothing")
    func sweptAndMoved() throws {
        let (first, rest) = Self.split
        let swept = first.replacingOccurrences(of: "value * 2", with: "value.doubled")
        let around = { (text: String) in text.replacingOccurrences(of: "values.count", with: "values.count + 1") }
        let sweep = [Self.movedFile: swept, Self.file: rest]
        let lateSweep = [Self.movedFile: around(swept), Self.file: rest]

        #expect(try Self.changed(after: [sweep, [Self.movedFile: around(swept)]]).isEmpty)
        #expect(try Self.changed(after: [[Self.file: around(first) + "\n" + rest], lateSweep]).isEmpty)
    }

    @Test("a commit editing a copy that a sweep edited too lists it, whichever is first")
    func editedAndSwept() throws {
        let sweeping = { (text: String) in text.replacingOccurrences(of: "total +=", with: "total &+=") }
        let fixed = Self.hosts.replacingOccurrences(of: Self.firstLoopEnd, with: Self.firstLoopEnd
            .replacingOccurrences(of: "value * 2", with: "value * 3"))
        let sweep = [Self.file: sweeping(Self.hosts)].merging(Self.other(1)) { first, _ in first }
        let lateSweep = [Self.file: sweeping(fixed)].merging(Self.other(2)) { first, _ in first }
        let first = [["Lib::func first(_: [Int]) -> Int"]]

        #expect(try Self.changed(after: [sweep, [Self.file: sweeping(fixed)]]) == first)
        #expect(try Self.changed(after: [[Self.file: fixed], lateSweep]) == first)
        // One of the commits after the sweep edited it, and another didn't.
        let around = sweeping(fixed).replacingOccurrences(of: "values.count", with: "values.count + 1")
        #expect(try Self.changed(after: [sweep, [Self.file: sweeping(fixed)], [Self.file: around]]) == first)
    }

    @Test("a commit editing a statement that a sweep put just before a copy it also edited lists nothing")
    func editedBeforeTheCopy() throws {
        let swept = Self.hosts.replacingOccurrences(
            of: "let base = values.count\n    var total = 0\n    for value in values {",
            with: "let base = values.count\n    var limit = 9\n    var total = 0\n    for value in values.sorted() {"
        )
        let edited = swept.replacingOccurrences(of: "var limit = 9", with: "var limit = 10")
        let sweep = [Self.file: swept].merging(Self.other(1)) { first, _ in first }

        #expect(edited != Self.hosts && edited != swept)
        #expect(try Self.changed(after: [sweep, [Self.file: edited]]).isEmpty)
    }

    @Test("a copy only a sweep edited isn't a changed one, whether or not its code can be read")
    func onlySwept() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let swept = Self.hosts.replacingOccurrences(of: "total +=", with: "total &+=")
        try repository.commit([Self.file: swept].merging(Self.other(1)) { first, _ in first }, "Sweep", day: 1)
        let workspace = try repository.workspace(withClones: true)
        let inputs = try workspace.signalInputs(for: try workspace.store.load(id: try repository.scan()))
        let copies = EarlierCopies(of: try #require(inputs.earlier), inputs: inputs)
        let units = copies.judged(by: .unread).classes.flatMap(\.units).flatMap(\.self)

        #expect(units.map(\.swept) == [true, true])
        #expect(units.map(\.changed) == [false, false])
    }

    @Test("of two copies in one function, the one whose lines the diff touches is the edited one")
    func bothInOneFunction() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let loop = "    for value in values {\n        total += value\n        total -= 1\n    }\n"
        let edited = loop.replacingOccurrences(of: "-= 1", with: "-= 2")
        let source = { (loops: String) in
            "func twice(_ values: [Int]) -> Int {\n    var total = 0\n\(loops)    return total\n}\n"
        }
        try repository.commit([Self.file: source(loop + loop)], "Add loops", day: 0)
        try repository.report([
            FakeClone(run: "--sequence", mass: 30, spans: [(Self.file, 3...6), (Self.file, 7...10)])
        ])
        try repository.scan()
        try repository.commit([Self.file: source(edited + loop)], "Fix one loop", day: 1)
        let signal = try repository.signal(.divergentClones, id: try repository.scan())

        #expect(signal.items.map(\.subject) == ["Lib::func twice(_: [Int]) -> Int"])
    }

    @Test("a copy edited in one place and still whole in another of the same function is edited")
    func copyHeldTwice() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let loop = "    for value in values {\n        total += value\n        total -= 1\n    }\n"
        let twice = "func twice(_ values: [Int]) -> Int {\n    var total = 0\n\(loop)\(loop)    return total\n}\n\n"
        let once = "func once(_ values: [Int]) -> Int {\n    var total = 1\n\(loop)    return total\n}\n"
        try repository.commit([Self.file: twice + once], "Add loops", day: 0)
        try repository.report([
            FakeClone(run: "--sequence", mass: 30, spans: [(Self.file, 3...6), (Self.file, 16...19)])
        ])
        try repository.scan()
        let edited = twice.replacingOccurrences(
            of: "\(loop)\(loop)",
            with: loop.replacingOccurrences(of: "-= 1", with: "-= 2") + loop
        )
        try repository.commit([Self.file: edited + once], "Fix one loop", day: 1)
        let signal = try repository.signal(.divergentClones, id: try repository.scan())

        #expect(signal.items.map(\.subject) == ["Lib::func once(_: [Int]) -> Int"])
    }

    @Test("a package in a folder of its repository is read there")
    func packageInAFolder() throws {
        let repository = try CloneRepository()
        defer { repository.remove() }
        let swept = Self.hosts.replacingOccurrences(of: "total +=", with: "total &+=")
        let around = swept.replacingOccurrences(of: "values.count", with: "values.count + 1")
        let versions = [
            [Self.file: Self.hosts].merging(Self.other(0)) { first, _ in first },
            [Self.file: swept].merging(Self.other(1)) { first, _ in first },
            [Self.file: around]
        ]
        try repository.repository.write([
            "Kit/Package.swift": "// swift-tools-version: 6.0\n",
            "Kit/.swiftstats.yml": "history:\n  bulk_files: 1\n"
        ])
        try repository.report([DivergentCloneTests.loops(["first", "second"])])
        let workspace = try SnapshotWorkspace(
            packageRoot: repository.repository.root.appendingPathComponent("Kit"),
            configurationFile: nil,
            storeOverride: nil,
            build: SnapshotHarness.build,
            describer: HistoryRepository.DiskDescriber(),
            tools: CloneHarness.locator(repository.tool)
        )
        var signals: [SignalResult] = []
        for (day, files) in versions.enumerated() {
            let inKit = Dictionary(uniqueKeysWithValues: files.map { ("Kit/" + $0.key, $0.value) })
            try repository.commit(inKit, "Commit \(day)", day: day)
            signals = try workspace.signals(id: workspace.scanWorkingTree().id)
        }

        let signal = try #require(signals.first { $0.name == .divergentClones })
        #expect(signal.candidates == 1)
        #expect(signal.items.isEmpty)
    }
}
