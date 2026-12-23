import Foundation
import Gherkin
@testable import SwiftStatsCore

/// Divergent clones (PRD §8).
extension StatsSteps {
    /// The columns of `Given SwiftCloneDetector finds a … clone at:`.
    enum CopyColumn: String, CaseIterable {
        /// The copy's file.
        case file
        /// Its first and last lines, as `3-5`.
        case lines
    }

    /// The columns of `Then the divergent clones are:`.
    enum DivergenceColumn: String, CaseIterable {
        /// The functions whose copies were edited.
        case changed
        /// The functions whose copies weren't.
        case unchanged
    }

    /// Defines the steps about clones.
    static func defineCloneSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try defineCloneStorySteps(in: &registry)
        try registry.define("SwiftStats compares the clones with the first commit's") { world, _ in
            world.divergentClones = try world.compareClones()
        }
        try registry.define("the divergent clones are:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: DivergenceColumn.self)
            let actual = try world.require(world.divergentClones).clones.map { clone in
                columns.map { $0 == .changed ? clone.changed : clone.unchanged }
            }
            try expectEqual(
                rows: actual,
                try includedRows(of: table),
                what: "The divergent clones",
                header: table.header
            )
        }
        try registry.define("there are no divergent clones") { world, _ in
            let found = try world.require(world.divergentClones).clones
            try expect(found.isEmpty, "\(found.map(\.changed).joined(separator: "; ")) changed alone.")
        }
    }

    /// Defines the steps that say which clone was found, and which commits
    /// followed.
    private static func defineCloneStorySteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("SwiftCloneDetector finds a {word} clone at:") { world, context in
            let kind = try text(context)
            guard let pass = CloneStory.passes[kind] else {
                let kinds = CloneStory.passes.keys.sorted().joined(separator: ", ")
                throw StepFailure("\"\(kind)\" isn't a kind of clone. The kinds are \(kinds).")
            }
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: CopyColumn.self)
            let copies = try includedRows(of: table).map { row in
                try StatsWorld.copy(Dictionary(uniqueKeysWithValues: zip(columns, row)))
            }
            try world.keep(StatsWorld.FoundClone(pass: pass, copies: copies), at: \.clone)
        }
        try registry.define("the later commit {string} writes the file {word}:") { world, context in
            var words = context.arguments.map(\.text)
            let path = words.removeLast()
            try world.change(path, to: try context.docString().content, in: words.joined())
        }
        try registry.define(
            "the later commit {string} replaces {string} with {string} in the file {word}"
        ) { world, context in
            var words = context.arguments.map(\.text)
            let path = words.removeLast()
            let new = words.removeLast()
            let old = words.removeLast()
            let source = try world.latestVersion().files[path] ?? ""
            let range = source.range(of: old)
            try expect(
                range != nil && range == source.range(of: old, options: .backwards),
                "\(path) doesn't hold \"\(old)\" once."
            )
            try world.change(path, to: source.replacingOccurrences(of: old, with: new), in: words.joined())
        }
    }
}

extension StatsWorld {
    /// The clone SwiftCloneDetector finds.
    struct FoundClone {
        /// The detector's option that finds it.
        let pass: String
        /// Its copies.
        let copies: [CloneStory.Copy]
    }

    /// What a When step found of the clones.
    struct DivergentCopies {
        /// The clones whose copies diverged, in the report's order.
        let clones: [Divergence]
    }

    /// A clone whose copies diverged.
    struct Divergence {
        /// The functions whose copies were edited, by key without the module.
        let changed: String
        /// The functions whose copies weren't.
        let unchanged: String
    }

    /// The copy a row of the table describes.
    static func copy(_ cells: [StatsSteps.CopyColumn: String]) throws -> CloneStory.Copy {
        let lines = (cells[.lines] ?? "").firstMatch(of: /^(\d+)-(\d+)$/)
        guard let start = lines.flatMap({ Int($0.1) }), let end = lines.flatMap({ Int($0.2) }), start <= end else {
            throw StepFailure("\"\(cells[.lines] ?? "")\" isn't a first and a last line, such as 3-5.")
        }
        return CloneStory.Copy(file: cells[.file] ?? "", start: start, end: end)
    }

    /// The names of `copies`' functions, by key without the module.
    private static func names(_ copies: [SignalItem.CloneCopy]) -> String {
        copies.map { HistoryMatcher.stripModule($0.family) }.joined(separator: ", ")
    }

    /// The package as the last commit so far leaves it.
    func latestVersion() throws -> CloneStory.Version {
        if let last = laterCommits.last {
            return last
        }
        var texts = Dictionary(try requireFiles().map { ($0.path, $0.source) }) { first, _ in first }
        texts[SwiftStatsConfiguration.fileName] = configurationText
        return CloneStory.Version(subject: "First commit", files: texts)
    }

    /// Has the later commit `subject` make the file at `path` hold `source`:
    /// the last commit, when that is its subject, else a new one after it.
    func change(_ path: String, to source: String, in subject: String) throws {
        let isInside = path.firstMatch(of: /^Sources\/[^\/]+\/./) != nil && path.contains("..") == false
        try expect(isInside, "\"\(path)\" isn't in a folder of Sources.")
        var version = try latestVersion()
        version.files[path] = source
        if laterCommits.last?.subject == subject {
            laterCommits[laterCommits.count - 1] = version
        } else {
            laterCommits.append(CloneStory.Version(subject: subject, files: version.files))
        }
    }

    /// The divergent clones of the last commit since the first.
    func compareClones() throws -> DivergentCopies {
        let clone = try require(clone)
        try expect(laterCommits.isEmpty == false, "There is no later commit to compare with the first.")
        let commits = laterCommits
        laterCommits = []
        let first = try latestVersion()
        let story = try CloneStory(pass: clone.pass, copies: clone.copies)
        defer { story.remove() }
        guard let signal = try story.divergentClones([first] + commits), signal.leftOut == nil else {
            throw StepFailure("SwiftStats couldn't compare the clones.")
        }
        try expect(signal.candidates == 1, "SwiftStats found no two copies in functions both commits have.")
        return DivergentCopies(clones: signal.items.compactMap { $0.clone?.divergence }.map { divergence in
            Divergence(changed: Self.names(divergence.changed), unchanged: Self.names(divergence.unchanged))
        })
    }
}
