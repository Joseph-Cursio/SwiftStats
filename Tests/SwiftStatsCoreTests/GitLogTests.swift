import Foundation
@testable import SwiftStatsCore
import Testing

/// Reading `git log`'s output (PRD §7.13): every commit git lists is read,
/// whatever characters its message and its files' names hold, by where its
/// fields are and never by what is in them.
@Suite("Git log")
struct GitLogTests {
    /// The shape's file in each repository.
    private static let shape = "Sources/Lib/Shape.swift"

    /// A repository whose first commit adds `func area()` to `file`.
    private static func repository(file: String) throws -> HistoryRepository {
        let repository = try HistoryRepository()
        try repository.write([file: HistorySources.area()])
        try repository.commit("Add the shape", day: 0)
        return repository
    }

    /// Every commit's hash, newest first.
    private static func hashes(in repository: HistoryRepository) throws -> [String] {
        try repository.git(["log", "--format=%H"]).split(separator: "\n").map(String.init)
    }

    /// Commits what is staged with `message`, and with `time` as its
    /// committer time whether or not git can read it.
    private static func commitByHand(_ message: Data, time: String, in repository: HistoryRepository) throws {
        let tree = try repository.git(["write-tree"])
        let parent = try repository.git(["rev-parse", "HEAD"])
        let person = "A <a@example.invalid>"
        let head = """
            tree \(tree)
            parent \(parent)
            author \(person) \(HistoryRepository.dayZero) +0000
            committer \(person) \(time) +0000


            """
        let object = repository.root.appendingPathComponent(".git/commit-by-hand")
        try (Data(head.utf8) + message).write(to: object)
        let hash = try repository.git(["hash-object", "-t", "commit", "-w", "--literally", object.path])
        try repository.git(["update-ref", "HEAD", hash])
    }

    /// Git's output, written with a bar for each NUL.
    private static func output(_ written: String) -> Data {
        Data(written.replacingOccurrences(of: "|", with: "\0").utf8)
    }

    @Test("a commit whose subject or body holds U+0001 is in the log, and counts for the functions it changed")
    func markerInMessage() throws {
        let repository = try Self.repository(file: Self.shape)
        defer { repository.remove() }
        try repository.write([Self.shape: HistorySources.area(extra: "_ = 1\n        ")])
        try repository.commit("Fix one \u{01} thing", day: 10)
        try repository.write([Self.shape: HistorySources.area(extra: "_ = 2\n        ")])
        try repository.commit("Fix another\n\nIt held a \u{01}.\n\n\u{01}\u{01}", day: 40)
        try repository.write([Self.shape: HistorySources.area(extra: "_ = 3\n        ")])
        try repository.commit("Tidy the area", day: 60)

        let history = try repository.history()

        #expect(try history.commitLog.map(\.hash) == Self.hashes(in: repository))
        #expect(history.commitLog.map(\.fix) == [false, true, true, false])
        #expect(history.fixCommits.map(\.subject) == ["Fix another", "Fix one \u{01} thing"])
        let area = try #require(history.family("func area()"))
        #expect(area.allChanges == 4)
        #expect(area.allFixes == 2)
        #expect(history.warnings.isEmpty)
    }

    @Test("a message that repeats git's own output is read as a message")
    func messageLikeOutput() throws {
        let repository = try Self.repository(file: Self.shape)
        defer { repository.remove() }
        let zeros = String(repeating: "0", count: 40)
        let entry = ":100644 100644 \(zeros) \(zeros) M"
        try repository.write([Self.shape: HistorySources.area(extra: "_ = 1\n        ")])
        try repository.commit("\u{01}\(zeros)\n\n\(entry)\n\u{01}\(zeros)\n\(entry)", day: 10)

        let commits = try GitHistoryWalk.commits(top: repository.root, commit: "HEAD", packagePath: "")

        #expect(try commits.map(\.hash) == Self.hashes(in: repository))
        #expect(commits.first?.subject == "\u{01}\(zeros)")
        #expect(commits.first?.body == "\(entry)\n\u{01}\(zeros)\n\(entry)\n")
        #expect(commits.first?.changes.map(\.newPath) == [Self.shape])
    }

    @Test("a commit that changed or renamed a file whose name holds U+0001 is read whole")
    func markerInPath() throws {
        let odd = "Sources/Lib/Sha\u{01}pe.swift"
        let repository = try Self.repository(file: odd)
        defer { repository.remove() }
        try repository.move(odd, to: "Sources/Lib/\u{01}.swift")
        try repository.commit("Move the shape", day: 10)

        let commits = try GitHistoryWalk.commits(top: repository.root, commit: "HEAD", packagePath: "")

        #expect(try commits.map(\.hash) == Self.hashes(in: repository))
        #expect(commits.first?.changes.map(\.oldPath) == [odd])
        #expect(commits.first?.changes.map(\.newPath) == ["Sources/Lib/\u{01}.swift"])
        let area = try repository.history().family("func area()")
        #expect(area?.firstSeen == HistoryCollector.date(HistoryRepository.dayZero))
    }

    @Test("a message that isn't UTF-8 is read as Latin-1, and its commit's file names as UTF-8 all the same")
    func latin1Message() throws {
        let cafe = "Sources/Lib/Café.swift"
        let repository = try Self.repository(file: cafe)
        defer { repository.remove() }
        try repository.write([cafe: HistorySources.area(extra: "_ = 1\n        ")])
        try repository.git(["add", "-A"])
        // `git commit` stores such a message as UTF-8, but other tools may
        // not, so the commit is written by hand: "Fix the café" in Latin-1.
        let time = String(HistoryRepository.dayZero + HistoryCollector.day)
        try Self.commitByHand(Data("Fix the caf".utf8) + [0xE9, 0x0A], time: time, in: repository)

        let commits = try GitHistoryWalk.commits(top: repository.root, commit: "HEAD", packagePath: "")

        #expect(commits.map(\.subject) == ["Fix the café", "Add the shape"])
        #expect(commits.first?.changes.map(\.newPath) == [cafe])
        #expect(try repository.history().family("func area()")?.allFixes == 1)
    }

    @Test(
        "a commit whose date git can't read counts, as an old one, and a warning names it",
        arguments: ["", "-100", "18446744073709551615"]
    )
    func unreadableDate(_ time: String) throws {
        let repository = try Self.repository(file: Self.shape)
        defer { repository.remove() }
        try repository.write(["README.md": "Shapes.\n"])
        try repository.git(["add", "-A"])
        try Self.commitByHand(Data("Write the readme\n".utf8), time: time, in: repository)
        try repository.write([Self.shape: HistorySources.area(extra: "_ = 1\n        ")])
        try repository.git(["add", "-A"])
        try Self.commitByHand(Data("Fix the area\n".utf8), time: time, in: repository)
        let damaged = try repository.git(["rev-parse", "HEAD"])
        try repository.write([Self.shape: HistorySources.area(extra: "_ = 2\n        ")])
        try repository.commit("Tidy the area", day: 10)

        let history = try repository.history()

        #expect(history.commitLog.map(\.date) == [
            HistoryCollector.date(HistoryRepository.dayZero + 10 * HistoryCollector.day),
            HistoryCollector.date(0),
            HistoryCollector.date(HistoryRepository.dayZero)
        ])
        #expect(history.commitLog.map(\.fix) == [false, true, false])
        let area = try #require(history.family("func area()"))
        #expect(area.allFixes == 1)
        #expect(area.fixes == 0)
        // Only the commit that is listed is named, not the readme's.
        #expect(history.warnings == ["git can't read the date of commit \(damaged), so it counts as made in 1970"])
    }

    @Test("a byte order mark that starts a subject, a body or a path is kept")
    func byteOrderMark() throws {
        let marked = "\u{FEFF}Shape.swift"
        let repository = try Self.repository(file: marked)
        defer { repository.remove() }
        try repository.write([marked: HistorySources.area(extra: "_ = 1\n        ")])
        try repository.commit("\u{FEFF}Tidy\n\n\u{FEFF}The area.", day: 10)

        let commit = try #require(
            GitHistoryWalk.commits(top: repository.root, commit: "HEAD", packagePath: "").first
        )

        // Compared by scalars, as a reader who counts them would.
        #expect(Array(commit.subject.unicodeScalars) == Array("\u{FEFF}Tidy".unicodeScalars))
        #expect(Array(commit.body.unicodeScalars) == Array("\u{FEFF}The area.\n".unicodeScalars))
        #expect(commit.changes.first?.newPath.map { Array($0.unicodeScalars) } == Array(marked.unicodeScalars))
    }

    @Test("commits with no changed file, and changes of every kind, are read from the package's directory")
    func layout() throws {
        let (old, new) = (String(repeating: "a", count: 40), String(repeating: "b", count: 40))
        let none = String(repeating: "0", count: 40)
        let output = [
            "\u{01}1|20|Nothing|||",
            "\u{01}2|10|Everything|Body\n||",
            "\n:000000 100644 \(none) \(new) A|Pkg/Added.swift|",
            ":100644 000000 \(old) \(none) D|Pkg/Deleted.swift|",
            ":100644 100644 \(old) \(new) R090|Pkg/Old.swift|Pkg/New.swift|",
            ":100644 100644 \(old) \(new) R090|Other/In.swift|Pkg/In.swift|",
            ":100644 100644 \(old) \(old) C100|Pkg/Origin.swift|Pkg/Copy.swift|",
            ":100644 100644 \(old) \(new) M|:100644 100644|"
        ]

        let commits = try GitLogReader.commits(in: Self.output(output.joined()), packagePath: "Pkg")

        #expect(commits == [
            HistoryCommit(hash: "1", time: 20, subject: "Nothing", body: "", changes: []),
            HistoryCommit(hash: "2", time: 10, subject: "Everything", body: "Body\n", changes: [
                FileChange(status: "A", oldPath: nil, newPath: "Added.swift", oldBlob: nil, newBlob: new),
                FileChange(status: "D", oldPath: "Deleted.swift", newPath: nil, oldBlob: old, newBlob: nil),
                FileChange(status: "R", oldPath: "Old.swift", newPath: "New.swift", oldBlob: old, newBlob: new),
                FileChange(status: "R", oldPath: nil, newPath: "In.swift", oldBlob: old, newBlob: new),
                FileChange(status: "C", oldPath: nil, newPath: "Copy.swift", oldBlob: nil, newBlob: old),
                FileChange(status: "M", oldPath: nil, newPath: nil, oldBlob: old, newBlob: new)
            ])
        ])
        #expect(try GitLogReader.commits(in: Data(), packagePath: "").isEmpty)
    }

    @Test(
        "output that isn't laid out as asked is an error, never a commit left out",
        arguments: [
            "stray",
            "stray|",
            "\u{01}2|10|Subject|Body||\u{01}3",
            "2|10|Subject|Body||",
            "\u{01}2|noon|Subject|Body||",
            "\u{01}2|10|Subject|",
            "\u{01}2|10|Subject|Body|more|",
            "\u{01}2|10|Subject|Body||stray|",
            "\u{01}2|10|Subject|Body||\n:100644 100644 a b|A.swift|",
            "\u{01}2|10|Subject|Body||\n:100644 100644 a b M|",
            "\u{01}2|10|Subject|Body||\n:100644 100644 a b R100|A.swift|"
        ]
    )
    func malformed(_ output: String) {
        #expect(throws: ScanError.self) {
            try GitLogReader.commits(in: Self.output(output), packagePath: "")
        }
    }
}
