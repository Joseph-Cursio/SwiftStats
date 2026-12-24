import Foundation
@testable import SwiftStatsCore
import Testing

/// Text in a repository that isn't UTF-8, and git settings that change what
/// git prints (PRD §7.13, issues 119, 120, 141 and 142): neither changes the
/// history, and one odd name or message spoils nothing beside it.
@Suite("Git text")
struct GitTextTests {
    /// The shape's file in each repository.
    private static let shape = "Sources/Lib/Shape.swift"

    /// A repository whose three commits each change `func area()`, the
    /// second with a subject that isn't ASCII.
    private static func repository() throws -> HistoryRepository {
        let repository = try HistoryRepository()
        for (day, subject) in ["Add the shape (#1)", "Fix 合計 (#2)", "Tidy the area (#3)"].enumerated() {
            try repository.write([
                shape: HistorySources.area(extra: "_ = \(day)\n        "),
                "Sources/Lib/Other.swift": "func other() -> Int { \(day) }\n"
            ])
            try repository.commit(subject, day: day)
        }
        return repository
    }

    /// The bytes of `before`, `byte` and `after`.
    private static func bytes(_ before: String, _ byte: UInt8, _ after: String) -> Data {
        Data(before.utf8) + [byte] + Data(after.utf8)
    }

    /// The committer time `day` days after day zero.
    private static func time(_ day: Int) -> String {
        String(HistoryRepository.dayZero + day * HistoryCollector.day)
    }

    @Test("a git setting for messages' encoding or files' order changes nothing", arguments: [
        ["i18n.logOutputEncoding", "SHIFT-JIS"],
        ["i18n.logOutputEncoding", "UTF-16"],
        ["i18n.commitEncoding", "UTF-16"],
        ["diff.orderFile", "/dev/null/missing"]
    ])
    func settings(_ setting: [String]) throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let plain = try repository.history()
        let line = try repository.workspace().firstParentLine()
        #expect(plain.fixCommits.map(\.subject) == ["Fix 合計 (#2)"])
        #expect(plain.mergeStyle == .squash)
        try repository.git(["config"] + setting)

        #expect(try repository.history() == plain)
        let workspace = try repository.workspace()
        #expect(try workspace.firstParentLine().map(\.commit) == line.map(\.commit))
        #expect(try workspace.firstParentLine().map(\.time) == line.map(\.time))
    }

    @Test("the order diff.orderFile gives a commit's files isn't the one the history reads them in")
    func fileOrder() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let order = repository.root.appendingPathComponent(".git/order")
        try Data("\(Self.shape)\n".utf8).write(to: order)
        try repository.git(["config", "diff.orderFile", order.path])

        let commits = try GitHistoryWalk.commits(top: repository.root, commit: "HEAD", packagePath: "")

        #expect(commits.first?.changes.map(\.newPath) == ["Sources/Lib/Other.swift", Self.shape])
    }

    @Test("a changed tree isn't taken for a clean one when diff.orderFile names no file")
    func missingOrderFile() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try repository.write([Self.shape: HistorySources.area()])
        let plain = GitReader.read(packageRoot: repository.root)
        #expect(plain.isDirty)
        try repository.git(["config", "diff.orderFile", "/dev/null/missing"])

        #expect(GitReader.read(packageRoot: repository.root) == plain)
        try FileManager.default.removeItem(at: repository.root.appendingPathComponent(Self.shape))
        #expect(try GitHistoryWalk.removedFiles(from: repository.root, since: "HEAD") == [Self.shape])
        #expect(try GitChanges.hunks(from: "HEAD~1", to: "HEAD", packagePath: "", in: repository.root).count == 2)
    }

    @Test("log.follow doesn't bring in a branch whose changes a merge threw away")
    func follow() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let main = try repository.git(["rev-parse", "HEAD"])
        try repository.write([Self.shape: HistorySources.area(extra: "_ = 7\n        ")])
        try repository.commit("Fix the area another way", day: 3)
        let side = try repository.git(["rev-parse", "HEAD"])
        try repository.git(["reset", "--hard", main])
        try repository.write([Self.shape: HistorySources.area(extra: "_ = 8\n        ")])
        try repository.commit("Widen the area", day: 4)
        try repository.git(["merge", "-s", "ours", "-m", "Merge the other way", side])
        let plain = try repository.history()
        #expect(plain.family("func area()")?.allChanges == 4)
        try repository.git(["config", "log.follow", "true"])

        #expect(try repository.history() == plain)
    }

    @Test("a setting for how diffs look doesn't make the same changes count as others", arguments: [
        "diff.context=1", "diff.interHunkContext=9", "diff.suppressBlankEmpty=true", "diff.relative=true",
        "diff.algorithm=patience", "diff.noprefix=true"
    ])
    func changesHash(setting: String) throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        let lines = (0..<40).map { $0.isMultiple(of: 5) ? "" : "// \($0)" }
        try repository.write(["Pkg/Notes.swift": lines.joined(separator: "\n")])
        try repository.commit("Add notes", day: 0)
        var changed = lines
        changed[11] = "// eleven"
        changed[21] = "// twenty-one"
        try repository.write(["Pkg/Notes.swift": changed.joined(separator: "\n")])
        let package = repository.root.appendingPathComponent("Pkg")
        let plain = GitReader.read(packageRoot: package)
        #expect(plain.isDirty)
        let parts = setting.split(separator: "=").map(String.init)
        try repository.git(["config"] + parts)

        #expect(GitReader.read(packageRoot: package) == plain)
    }

    @Test("a fix that .git-blame-ignore-revs names is ignored, though a comment there isn't UTF-8")
    func ignoreFile() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let fix = try repository.git(["rev-parse", "HEAD~1"])
        let list = Self.bytes("# caf", 0xE9, "\n\(fix)\n")
        try list.write(to: repository.root.appendingPathComponent(".git-blame-ignore-revs"))
        try repository.commit("List the sweeps", day: 3)

        let history = try repository.history()

        #expect(history.fixCommits.map(\.excluded) == ["ignored"])
        #expect(history.family("func area()")?.allFixes == 0)
    }

    @Test("a file whose name isn't UTF-8 takes no other file's history")
    func latin1Name() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        try repository.stage("Soup\n", at: Self.bytes("caf", 0xE9, ".txt"))
        try repository.commitByHand(Data("Add a menu\n".utf8), time: Self.time(3))

        let history = try repository.history()

        #expect(history.family("func area()")?.allChanges == 3)
        #expect(history.family("func area()")?.tracedBy == .key)
        #expect(history.warnings.isEmpty)
        let files = try GitHistoryWalk.files(top: repository.root, commit: "HEAD", packagePath: "")
        #expect(files.keys.sorted() == ["Package.swift", "Sources/Lib/Other.swift", Self.shape, "café.txt"])
    }

    @Test("a function keeps its history when its file's name is put right without a commit")
    func latin1SwiftFile() throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let name = Self.bytes("Sources/Lib/Caf", 0xE9, ".swift")
        try repository.stage("func soup() -> Int { 1 }\n", at: name)
        try repository.commitByHand(Data("Add soup\n".utf8), time: Self.time(3))
        try repository.stage("func soup() -> Int { 2 }\n", at: name)
        try repository.commitByHand(Data("Fix soup\n".utf8), time: Self.time(4))
        #expect(try GitHistoryWalk.removedFiles(from: repository.root, since: "HEAD") == ["Sources/Lib/Café.swift"])

        for path in ["Sources/Lib/Cafe.swift", "Sources/Lib/Café.swift"] {
            try repository.write([path: "func soup() -> Int { 2 }\n"])
            let soup = try #require(try repository.history().family("func soup()"))
            #expect(soup.file == path)
            #expect(soup.allChanges == 2)
            #expect(soup.allFixes == 1)
            try FileManager.default.removeItem(at: repository.root.appendingPathComponent(path))
        }
    }

    // Git lists files by their names' bytes, so the odd name comes after
    // the UTF-8 one for é, 0xC3 0xA9, and before it for À, 0xC3 0x80.
    @Test("a name that isn't UTF-8 never takes the place of the file it would read as", arguments: [
        ("é", UInt8(0xE9)), ("À", UInt8(0xC0))
    ])
    func sameName(letter: String, byte: UInt8) throws {
        let repository = try Self.repository()
        defer { repository.remove() }
        let path = "Sources/Lib/\(letter).swift"
        try repository.write([path: "func right() {}\n", "same.txt": "func right() {}\n"])
        try repository.git(["add", "-A"])
        let blob = try repository.git(["rev-parse", ":same.txt"])
        try repository.stage("func wrong() {}\n", at: Self.bytes("Sources/Lib/", byte, ".swift"))
        try repository.commitByHand(Data("Add both\n".utf8), time: Self.time(3))

        #expect(try GitHistoryWalk.files(top: repository.root, commit: "HEAD", packagePath: "")[path] == blob)
        #expect(try GitHistoryWalk.removedFiles(from: repository.root, since: "HEAD").isEmpty)
    }

    @Test("a subject that isn't UTF-8 counts for the merge style like any other")
    func latin1MergeStyle() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write([Self.shape: HistorySources.area()])
        try repository.commit("Add the shape", day: 0)
        for number in 2...4 {
            try repository.write([Self.shape: HistorySources.area(extra: "_ = \(number)\n        ")])
            try repository.git(["add", "-A"])
            try repository.commitByHand(
                Self.bytes("Add caf", 0xE9, " prices (#\(number))\n"),
                time: Self.time(number)
            )
        }

        let history = try repository.history()

        #expect(history.mergeStyle == .squash)
        #expect(history.commits == 4)
    }
}
