import Gherkin
@testable import SwiftStatsCore

/// The copy of the package a mutation run tests (PRD §7.9).
extension StatsSteps {
    /// Defines the steps about the copy.
    static func defineMutationCopySteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try defineMutationCopyContents(in: &registry)
        try defineMutationCopyRuns(in: &registry)
        try defineMutationCopyChecks(in: &registry)
    }

    /// Defines the steps that say what the package has.
    private static func defineMutationCopyContents(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the submodule {word} holds the file {word}:") { world, context in
            let (folder, path) = try twoWords(context)
            let text = try fileText(context)
            try world.expectFirst(world.copyContents.submodules[folder]?[path] == nil)
            world.copyContents.submodules[folder, default: [:]][path] = text
        }
        try registry.define("the untracked repository {word} holds the file {word}:") { world, context in
            let (folder, path) = try twoWords(context)
            let text = try fileText(context)
            try world.expectFirst(world.copyContents.untracked[folder]?[path] == nil)
            world.copyContents.untracked[folder, default: [:]][path] = text
        }
        try registry.define("an edit that isn't committed makes the file {word}:") { world, context in
            let path = try text(context)
            try world.expectFirst(world.copyContents.edits[path] == nil)
            world.copyContents.edits[path] = try fileText(context)
        }
        try registry.define("the tests build only with the file {word}, which git ignores") { world, context in
            try world.keep(text(context), at: \.copyContents.ignored)
        }
        try registry.define("the file {word} can't be read") { world, context in
            try world.keep(text(context), at: \.copyContents.unreadable)
        }
        try registry.define("the file {word} is locked") { world, context in
            try world.keep(text(context), at: \.copyContents.locked)
        }
        try registry.define("a later commit of the submodule {word} makes its file {word}:") { world, context in
            let (folder, path) = try twoWords(context)
            let text = try fileText(context)
            try world.expectFirst(world.copyContents.laterSubmodules[folder]?[path] == nil)
            world.copyContents.laterSubmodules[folder, default: [:]][path] = text
        }
        try registry.define("an edit after the mutation run makes the file {word}:") { world, context in
            let path = try text(context)
            try world.expectFirst(world.copyContents.laterEdits[path] == nil)
            world.copyContents.laterEdits[path] = try fileText(context)
        }
    }

    /// Defines the steps that run the mutations.
    private static func defineMutationCopyRuns(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("SwiftStats runs the mutations of the package") { world, _ in
            let version = try world.latestVersion()
            let story = try MutationCopyStory(contents: world.copyContents)
            defer { story.remove() }
            world.testedCopy = try story.scanned(version)
        }
        try registry.define(
            "SwiftStats runs the mutations of what changed with the submodule's later commit"
        ) { world, _ in
            let version = try world.latestVersion()
            let story = try MutationCopyStory(contents: world.copyContents)
            defer { story.remove() }
            world.testedCopy = try story.scannedSinceSubmodules(version)
        }
        try registry.define("SwiftStats scans the package again after its mutation run") { world, _ in
            let version = try world.latestVersion()
            let story = try MutationCopyStory(contents: world.copyContents)
            defer { story.remove() }
            world.nextScanRefusal = .some(try story.refusalOfNextScan(version))
        }
    }

    /// Defines the steps that say what came of it.
    private static func defineMutationCopyChecks(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("that scan can't keep the mutation results, since {string}") { world, context in
            guard let refusal = try world.require(world.nextScanRefusal) else {
                throw StepFailure("The scan kept them.")
            }
            try expect(try refusal == text(context), "It can't, since \"\(refusal)\".")
        }
        try registry.define("SwiftMutator isn't given the file {word}") { world, context in
            let copy = try world.require(world.testedCopy)
            try expect(copy.failure == nil, "The mutation run failed: \(copy.failure ?? "").")
            let path = try text(context)
            try expect(copy.given[path] == nil, "It is given \(path).")
        }
        try registry.define("the copy is removed, and the file {word} is still locked") { world, context in
            let copy = try world.require(world.testedCopy)
            try expect(copy.failure == nil, "The mutation run failed: \(copy.failure ?? "").")
            try expect(copy.isCopyLeft == false, "The copy is still there.")
            let path = try text(context)
            try expect(copy.locked == path, "\(path) isn't locked.")
        }
        try registry.define("the mutation run's note ends with {string}") { world, context in
            let copy = try world.require(world.testedCopy)
            guard let note = copy.note else {
                throw StepFailure("There is no note" + (copy.failure.map { ": \($0)" } ?? "") + ".")
            }
            try expect(try note.hasSuffix(text(context)), "The note is \"\(note)\".")
        }
        try registry.define("SwiftMutator is given the file {word}:") { world, context in
            let copy = try world.require(world.testedCopy)
            let path = try text(context)
            guard let found = copy.given[path] else {
                throw StepFailure("It isn't given \(path)" + (copy.failure.map { ": \($0)" } ?? "") + ".")
            }
            try expect(try found == fileText(context), "The file is:\n\(found)")
        }
        try registry.define("the mutation run fails, since {string}") { world, context in
            guard let failure = try world.require(world.testedCopy).failure else {
                throw StepFailure("The mutation run didn't fail.")
            }
            try expect(try failure == text(context), "It fails, since \"\(failure)\".")
        }
    }

    /// The step's doc string as a file's text, whose last line ends.
    private static func fileText(_ context: StepContext) throws -> String {
        try context.docString().content + "\n"
    }

    /// The step's two words.
    private static func twoWords(_ context: StepContext) throws -> (String, String) {
        guard let folder = context.arguments.first, let file = context.arguments.dropFirst().first else {
            throw StepFailure("\"\(context.step.text)\" needs a folder and a file.")
        }
        return (folder.text, file.text)
    }
}
