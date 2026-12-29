import Foundation
import Gherkin
@testable import SwiftStatsCore

/// A scenario's package in a git repository, on which the built `swiftstats`
/// is run. Everything the scenario writes is in one temporary folder, the
/// user's home as the tool sees it included, and is removed with it.
final class PackageStory {
    /// What a commit does to the functions it names.
    struct Edits {
        /// The functions it adds a line to.
        let adding: [String]
        /// The functions whose last such line it rewrites.
        let rewriting: [String]
        /// The functions it takes that line out of.
        let removing: [String]

        /// Whether it changes none.
        var isEmpty: Bool {
            adding.isEmpty && rewriting.isEmpty && removing.isEmpty
        }
    }

    /// A time zone west of Greenwich, whose evening a commit made at
    /// midnight UTC falls in, so a day read in local time is another day.
    private static let timeZone = "America/New_York"

    /// The repository, the stand-ins beside it.
    private let repository: StoryRepository
    /// The day of the last commit; nil before the first.
    private var lastDay: Int?
    /// How many of the scenario's files are written.
    private var written = 0
    /// Whether the scenario's configuration is written.
    private var isConfigured = false
    /// The Swift files on disk.
    private var sources: PackageSources

    /// The home folder the tool sees.
    private var home: URL {
        repository.folder.appendingPathComponent("home")
    }

    /// The folder for the tool's temporary files.
    private var temporary: URL {
        repository.folder.appendingPathComponent("temporary")
    }

    /// All the environment the tool gets.
    private var environment: [String: String] {
        var values = [
            "PATH": "/usr/bin:/bin:\(repository.tools.path)",
            "HOME": home.path,
            // SwiftPM asks Foundation for the home folder, which reads this.
            "CFFIXED_USER_HOME": home.path,
            "TMPDIR": temporary.path,
            "TZ": Self.timeZone,
            // As in `KilledScanStory`, a profile isn't left among the tests'.
            "LLVM_PROFILE_FILE": temporary.appendingPathComponent("%p.profraw").path
        ]
        // Which Xcode the `swift` and `git` in /usr/bin are.
        values["DEVELOPER_DIR"] = ProcessInfo.processInfo.environment["DEVELOPER_DIR"]
        return values
    }

    /// A package without files, yet to be committed.
    init() throws {
        repository = try StoryRepository()
        sources = PackageSources(repository: repository)
        for folder in [home, temporary] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    /// Fails unless `path` stays inside the package's folder, and out of
    /// git's own.
    static func expectInside(_ path: String) throws {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        try expect(
            path.isEmpty == false && path.hasPrefix("/") == false && path.hasPrefix("~") == false
                && parts.contains { ["", ".", "..", ".git"].contains($0.lowercased()) } == false,
            "\"\(path)\" isn't a path inside the package's folder, and a scenario can't use any other."
        )
    }

    /// The arguments of `command`, a whole command line that starts with
    /// `swiftstats`, split at spaces. A path that leads out of the package's
    /// folder fails, in a value given with `=` too.
    static func arguments(of command: String) throws -> [String] {
        let words = command.split(separator: " ").map(String.init)
        try expect(words.first == BuiltTool.name, "\"\(command)\" doesn't start with \(BuiltTool.name).")
        let arguments = Array(words.dropFirst())
        for argument in arguments {
            // `-o/tmp/x` and `--output=/tmp/x` hold a path as well.
            let isOption = argument.hasPrefix("-")
            let parts = argument.split { $0 == "/" || $0 == "=" }
            try expect(
                argument.hasPrefix("/") == false && argument.hasPrefix("~") == false && parts.contains("..") == false
                    && (isOption && argument.contains("/")) == false,
                "\"\(argument)\" may lead out of the package's folder, which a scenario can't do."
            )
        }
        return arguments
    }

    /// Fails when `text`, a configuration, names a store or a tool outside
    /// the package's folder. One SwiftStats refuses names none.
    private static func expectPathsInside(in text: String) throws {
        let name = SwiftStatsConfiguration.fileName
        guard let configuration = try? SwiftStatsConfiguration.parse(text, path: name) else {
            return
        }
        for path in [configuration.store] + configuration.collectors.values.map(\.path) {
            try path.map { try expectInside($0) }
        }
    }

    /// Commits the files as they now stand, the first time those `world`
    /// holds, on day `day` with the message `subject`.
    func commit(_ world: StatsWorld, day: Int, subject: String) throws {
        if let lastDay {
            try expect(day >= lastDay, "Day \(day) is before day \(lastDay), the last commit's.")
        } else {
            try expect(day == 0, "The first commit is on day 0, as days are counted from it.")
        }
        try flush(world)
        try repository.commit(CloneStory.Version(subject: subject, files: [:]), day: day)
        lastDay = day
    }

    /// Commits `edits` on day `day` with the message `subject`. The first
    /// commit is the files as the scenario wrote them, so it has none.
    func commit(_ edits: Edits, _ world: StatsWorld, day: Int, subject: String) throws {
        try expect(
            edits.isEmpty == (lastDay == nil),
            lastDay == nil ? "The first commit adds the files as they are, so it changes no function."
                : "\"\(subject)\" changes no function."
        )
        try flush(world)
        try edits.adding.forEach { try sources.addLine(to: $0) }
        try edits.rewriting.forEach { try sources.rewriteLine(of: $0) }
        try edits.removing.forEach { try sources.removeLine(of: $0) }
        try commit(world, day: day, subject: subject)
    }

    /// Goes on with the branch `name`, a new one from the current commit
    /// when there is none.
    func checkOut(_ name: String, _ world: StatsWorld) throws {
        try expect(lastDay != nil, "Nothing is committed yet, so no branch can start.")
        try flush(world)
        try expect(repository.isClean(), "Some files aren't committed yet, so they would move to \(name).")
        try repository.checkOut(name)
    }

    /// Merges the branch `name` into `main` on day `day`, with a commit of
    /// its own, and goes on there.
    func merge(_ name: String, _ world: StatsWorld, day: Int) throws {
        guard let lastDay else {
            throw StepFailure("Nothing is committed yet, so there is no branch to merge.")
        }
        try expect(day >= lastDay, "Day \(day) is before day \(lastDay), the last commit's.")
        try flush(world)
        try expect(repository.isClean(), "Some files aren't committed yet, so they would be in no commit.")
        try repository.merge(name, day: day)
        self.lastDay = day
    }

    /// Makes the file at `path`, which the package has, hold `text`.
    func change(_ path: String, to text: String, _ world: StatsWorld) throws {
        try flush(world)
        try Self.expectInside(path)
        let file = repository.root.appendingPathComponent(path)
        try expect(FileManager.default.fileExists(atPath: file.path), "The package has no \(path) to change.")
        // One with a dependency would send SwiftPM to the network.
        try expect(
            path.lowercased() != "package.swift",
            "The manifest is made from the files, so a scenario can't change it."
        )
        if path.hasSuffix(".swift") {
            try expect(SourceDecoding.parse(text).hasError == false, "\(path) doesn't parse.")
        } else {
            try Self.expectPathsInside(in: text)
        }
        try repository.write([path: text], in: repository.root)
    }

    /// Writes a stand-in for SwiftLint of this version, on the PATH when
    /// `path` is nil, else at `path` in the package.
    func writeSwiftLint(version: String, at path: String?) throws {
        try expect(version.allSatisfy { $0.isNumber || $0 == "." }, "\"\(version)\" isn't a version, such as 1.2.3.")
        let script = SwiftLintStory.tool(version: version, scratch: temporary)
        guard let path else {
            _ = try repository.writeTool(SwiftLintAdapter.name, script)
            return
        }
        try Self.expectInside(path)
        try repository.write([path: script], in: repository.root)
        let tool = repository.root.appendingPathComponent(path)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
    }

    /// Runs the command line `command` in the package's folder. What isn't
    /// committed yet when nothing is becomes the first commit.
    func run(_ command: String, _ world: StatsWorld) throws -> BuiltTool.Run {
        let arguments = try Self.arguments(of: command)
        if lastDay == nil {
            try commit(world, day: 0, subject: "Add the package")
        }
        try flush(world)
        return try BuiltTool.run(
            BuiltTool.swiftstats(),
            arguments,
            in: repository.root,
            environment: environment,
            logs: temporary
        )
    }

    /// Writes the files and the configuration `world` holds that aren't
    /// written yet, and a manifest of the targets there are. From then on,
    /// the files on disk are the package.
    private func flush(_ world: StatsWorld) throws {
        try expect(
            world.lintConfiguration == nil && world.untargetedFiles.isEmpty,
            "SwiftLint's configuration and files of no target aren't written in a package that commands run on."
        )
        if let text = world.configurationText, isConfigured == false {
            try Self.expectPathsInside(in: text)
            try repository.write([SwiftStatsConfiguration.fileName: text + "\n"], in: repository.root)
            isConfigured = true
        }
        guard written < world.files.count else {
            return
        }
        for file in world.files[written...] {
            try Self.expectInside(file.path)
            let folders = ["Sources", "Tests"].map { "\($0)/\(file.module)/" }
            try expect(
                folders.contains(where: file.path.hasPrefix) && file.link == nil,
                "\(file.path) must be a file in \(folders.joined(separator: " or ")), where SwiftPM looks for it."
            )
            try repository.write([file.path: file.source], in: repository.root)
        }
        written = world.files.count
        try repository.write(["Package.swift": sources.manifest], in: repository.root)
    }

    deinit {
        repository.remove()
    }
}
