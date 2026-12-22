import Gherkin
@testable import SwiftStatsCore

/// Which commits are fixes (PRD §7.13).
extension StatsSteps {
    /// The columns `Given the commits:` can have.
    enum CommitColumn: String, CaseIterable {
        /// The message's first paragraph, git's `%s`.
        case subject
        /// The rest of the message, git's `%b`; empty when left out.
        case body
        /// The commit's hash; one no list names when left out.
        case hash
        /// How many of the package's Swift files it changed; 1 when left out.
        case files
    }

    /// The columns `Then the commits are judged:` can have.
    enum JudgementColumn: String, CaseIterable {
        /// The commit, by its subject.
        case subject
        /// `yes` when the commit counts as a fix, else `no`.
        case fix
        /// Why a commit a fix pattern matches doesn't count, as the report
        /// words it; empty for a fix, and for a commit no fix pattern matches.
        case reason = "why not"
    }

    /// How many digits a full commit hash has.
    private static let hashLength = 40

    /// Defines the steps about commits.
    static func defineCommitSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the commits:") { world, context in
            let table = try context.dataTable()
            let columns = try columns(of: table, as: CommitColumn.self)
            try world.expectFirst(world.commits.isEmpty)
            world.commits = try table.rows.dropFirst().enumerated().map { index, row in
                try commit(Dictionary(uniqueKeysWithValues: zip(columns, row)), number: index)
            }
        }
        try registry.define(".git-blame-ignore-revs holds:") { world, context in
            try world.keep(context.docString().content, at: \.ignoreRevsText)
        }
        try registry.define("SwiftStats classifies the commits") { world, _ in
            world.judgements = try world.judgeCommits()
        }
        try registry.define("the commits are judged:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: JudgementColumn.self)
            let actual = zip(world.commits, try world.require(world.judgements).facts).map { commit, facts in
                columns.map { value(of: $0, commit: commit, facts: facts) }
            }
            try expectEqual(
                rows: actual,
                Array(table.rows.dropFirst()),
                what: "The commits",
                header: table.header
            )
        }
    }

    /// The commit a row of `Given the commits:` describes.
    private static func commit(_ cells: [CommitColumn: String], number: Int) throws -> HistoryCommit {
        guard let files = Int(cells[.files] ?? "1"), files > 0 else {
            throw StepFailure("\"files\" is how many Swift files the commit changed, a number of at least 1.")
        }
        // No list names a hash of zeros and the commit's number.
        let digits = String(number)
        let body = cells[.body] ?? ""
        let hash = cells[.hash] ?? String(repeating: "0", count: hashLength - digits.count) + digits
        return HistoryCommit(
            hash: hash,
            time: 0,
            subject: cells[.subject] ?? "",
            // git ends a body with a line break.
            body: body.isEmpty ? "" : body + "\n",
            changes: (1...files).map { file in
                let path = "Sources/Lib/File\(file).swift"
                return FileChange(status: "M", oldPath: path, newPath: path, oldBlob: nil, newBlob: nil)
            }
        )
    }

    /// What `facts` say about `commit` in `column`.
    private static func value(of column: JudgementColumn, commit: HistoryCommit, facts: CommitFacts) -> String {
        switch column {
        case .subject:
            commit.subject

        case .fix:
            facts.isFix ? "yes" : "no"

        case .reason:
            facts.matchesFix ? facts.exclusion ?? "" : ""
        }
    }
}

extension StatsWorld {
    /// What each commit counts as, under the scenario's configuration and
    /// `.git-blame-ignore-revs`.
    func judgeCommits() throws -> Judgements {
        try expect(commits.isEmpty == false, "No commits yet: \"Given the commits:\" comes first.")
        guard case .read(let configuration) = try readConfiguration() else {
            throw StepFailure("The configuration is refused, so no commit is classified.")
        }
        let classifier = CommitClassifier(
            options: configuration.history,
            ignored: CommitClassifier.ignoreRevs(in: ignoreRevsText ?? ""),
            windowStart: 0,
            modules: ModuleMap(targets: [], anchorTree: [], excluded: [])
        )
        return Judgements(facts: commits.map(classifier.facts))
    }
}
