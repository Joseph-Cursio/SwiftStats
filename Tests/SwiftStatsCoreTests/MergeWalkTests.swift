import Foundation
@testable import SwiftStatsCore
import Testing

/// Which merge brought a commit in, and what the merge is called (PRD
/// §7.13, issue 179).
@Suite("The merge that brought a commit in")
struct MergeWalkTests {
    /// A merge's message, with what is read from it.
    struct Message: Sendable {
        /// The subject.
        let subject: String
        /// The body.
        var body = ""
        /// The branch it names.
        let branch: String?
        /// Its title.
        let title: String
        /// Whose work it brings in.
        var work = MergeCommit.Work.branch
    }

    /// Messages git, GitHub and GitLab write.
    private static let messages: [Message] = [
        Message(
            subject: "Merge pull request #7 from owner/fix/total",
            body: "\nRound to the penny\n\nIt was off.\n",
            branch: "fix/total",
            title: "Round to the penny"
        ),
        Message(subject: "Merge pull request #7 from owner/total", branch: "total", title: ""),
        Message(subject: "Merge branch 'fix/total'", branch: "fix/total", title: ""),
        Message(
            subject: "Merge branch 'fix/total' into 'main'",
            body: "Fix the total\n\nCloses #7\n",
            branch: "fix/total",
            title: "Fix the total"
        ),
        Message(subject: "Merge branch 'main' into fix/total", branch: "main", title: "", work: .mainLine),
        Message(subject: "Merge branch 'develop'", branch: "develop", title: "", work: .mainLine),
        Message(subject: "Merge branch 'main' of github.com:owner/till", branch: "main", title: "", work: .mainLine),
        Message(
            subject: "Merge branch 'fix/total' of github.com:owner/till into fix/total",
            branch: "fix/total",
            title: "",
            work: .sameLine
        ),
        Message(
            subject: "Merge remote-tracking branch 'origin/total' into total",
            branch: "total",
            title: "",
            work: .sameLine
        ),
        // A fork's main branch holds one pull request's work.
        Message(subject: "Merge pull request #7 from owner/main", body: "Fix it", branch: "main", title: "Fix it"),
        Message(subject: "Merge branch 'main' into 'main'", body: "Fix it", branch: "main", title: "Fix it"),
        Message(subject: "Merge branch 'owner:main' into main", branch: "main", title: "", work: .sameLine),
        // A release hands over many pieces of work.
        Message(subject: "Merge pull request #7 from owner/develop", branch: "develop", title: "", work: .mainLine),
        Message(
            subject: "Merge branch 'develop' into 'main'",
            body: "Release 2",
            branch: "develop",
            title: "Release 2",
            work: .mainLine
        ),
        // An octopus merge's branches aren't read.
        Message(
            subject: "Merge branches 'fix/a' and 'fix/b'",
            branch: nil,
            title: "Merge branches 'fix/a' and 'fix/b'"
        ),
        Message(
            subject: "Merge remote-tracking branch 'origin/fix/total' into main",
            branch: "fix/total",
            title: ""
        ),
        Message(subject: "Fix the total (#7)", body: "It was off.\n", branch: nil, title: "Fix the total (#7)"),
        Message(subject: "Merge the two tills", branch: nil, title: "Merge the two tills")
    ]

    /// Each graph lists a commit, then its parents, the branch merged into
    /// first; with it, the merge each commit belongs to.
    private static let graphs: [([String], [String: String])] = [
        // A branch of two commits, beside one on the main line.
        (["M b2 a2", "b2 a1", "a2 a1"], ["a2": "M"]),
        (["M a2 b2", "b2 b1", "b1 a1", "a2 a1", "a1"], ["b2": "M", "b1": "M"]),
        // Branch c went into branch b first.
        (["M a2 N", "N b1 c1", "c1 b1", "b1 a1", "a2 a1", "a1"], ["N": "M", "b1": "M", "c1": "N"]),
        // The main line went into the branch before the branch was merged.
        (["M a2 b2", "b2 N", "N b1 a2", "b1 a1", "a2 a1", "a1"], ["b2": "M", "N": "M", "b1": "M"]),
        // Two branches in one merge.
        (["M a1 b1 c1", "b1 a1", "c1 a1", "a1"], ["b1": "M", "c1": "M"]),
        // The branch starts before the oldest commit a shallow clone holds.
        (["M a2 b1", "a2", "b1 a0"], ["b1": "M"]),
        // No common start.
        (["M a1 b1", "a1", "b1"], ["b1": "M"])
    ]

    @Test("a merge's branch, title and work are read from what git, GitHub and GitLab write", arguments: messages)
    func read(message: Message) {
        let merge = MergeCommit(hash: "1", subject: message.subject, body: message.body)

        #expect(merge.branch == message.branch)
        #expect(merge.title == message.title)
        #expect(merge.work == message.work)
    }

    @Test("a commit belongs to the innermost merge that brought it in, or on the main line to none", arguments: graphs)
    func origins(graph: [String], expected: [String: String]) {
        let parents = Dictionary(uniqueKeysWithValues: graph.map { line in
            let hashes = line.split(separator: " ").map(String.init)
            return (hashes[0], Array(hashes.dropFirst()))
        })

        #expect(MergeWalk.origins(tip: "M", parents: parents, works: [:]) == expected)
    }

    @Test("what git pull merged into a branch belongs to that branch's merge, and the main line's work to none")
    func keepingUp() {
        // P joins the two copies of branch b, which M then merges.
        let pulled = ["M": ["a1", "b3"], "b3": ["P"], "P": ["b2", "c1"], "b2": ["a1"], "c1": ["a1"], "a1": []]
        #expect(MergeWalk.origins(tip: "M", parents: pulled, works: ["P": .sameLine])
            == ["b3": "M", "P": "M", "b2": "M", "c1": "M"])

        // A feature branch f takes in the main line, with the merge N in it.
        let synced = [
            "f2": ["S"], "S": ["f1", "N"], "f1": ["a1"], "N": ["a2", "b1"], "a2": ["a1"], "b1": ["a1"], "a1": []
        ]
        #expect(MergeWalk.origins(tip: "f2", parents: synced, works: ["S": .mainLine]) == ["b1": "N"])
    }

    @Test("ten thousand merges, each into the next one's branch, are followed")
    func deepNesting() {
        var parents = ["m0": [], "b0": []] as [String: [String]]
        for depth in 1...10_000 {
            parents["b\(depth)"] = []
            parents["m\(depth)"] = ["b\(depth)", "m\(depth - 1)"]
        }

        let origins = MergeWalk.origins(tip: "m10000", parents: parents, works: [:])

        #expect(origins["m0"] == "m1")
        #expect(origins["b9999"] == "m10000")
        #expect(origins["b10000"] == nil)
    }

    @Test("in a repository, what a branch pulled is its merge's, and what it took from the main line no merge's")
    func keepingUpInARepository() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        // Commits a file of its own on the current branch.
        func commit(_ name: String) throws -> String {
            try repository.write(["Sources/Lib/\(name).swift": "func \(name)() {}\n"])
            return try repository.commit("Add \(name)", day: 0)
        }
        _ = try commit("start")
        try repository.git(["branch", "fix/till"])
        try repository.git(["checkout", "-q", "-b", "other-copy", "fix/till"])
        let pulled = try commit("pulled")
        try repository.git(["checkout", "-q", "main"])
        let onMain = try commit("onMain")
        try repository.git(["checkout", "-q", "fix/till"])
        let own = try commit("own")
        let pull = "Merge branch 'fix/till' of github.com:owner/till into fix/till"
        try repository.git(["merge", "-q", "--no-ff", "-m", pull, "other-copy"])
        try repository.git(["merge", "-q", "--no-ff", "-m", "Merge branch 'main' into fix/till", "main"])

        let onBranch = try MergeWalk.merges(top: repository.root, commit: "HEAD")
        #expect([pulled, onMain, own].map { onBranch[$0] } == [nil, nil, nil])

        try repository.git(["checkout", "-q", "main"])
        try repository.git(["merge", "-q", "--no-ff", "-m", "Merge pull request #1 from owner/fix/till", "fix/till"])
        let merge = try repository.git(["rev-parse", "HEAD"])
        let merged = try MergeWalk.merges(top: repository.root, commit: "HEAD")
        #expect([pulled, onMain, own].map { merged[$0]?.hash } == [merge, nil, merge])
    }

    @Test("a repository's merges are read with their messages, and one without merges has none")
    func repository() throws {
        let repository = try HistoryRepository()
        defer { repository.remove() }
        try repository.write(["Sources/Lib/Shape.swift": HistorySources.area()])
        let first = try repository.commit("Add the shape", day: 0)
        #expect(try MergeWalk.merges(top: repository.root, commit: "HEAD").isEmpty)

        try repository.write(["Sources/Lib/Shape.swift": HistorySources.area(extra: "_ = 1\n        ")])
        let (merged, merge) = try repository.merge(
            branch: "fix/area",
            commits: ["Count the corners"],
            message: "Merge pull request #1 from owner/fix/area\n\nCaf\u{E9} corners",
            day: 1
        ) { _ in /* The change is already written. */ }

        let merges = try MergeWalk.merges(top: repository.root, commit: "HEAD")
        #expect(merges.count == 1)
        #expect(merges[first] == nil)
        let commit = try #require(merged.first)
        let found = try #require(merges[commit])
        #expect(found.hash == merge)
        #expect(found.branch == "fix/area")
        #expect(found.title == "Caf\u{E9} corners")
    }
}
