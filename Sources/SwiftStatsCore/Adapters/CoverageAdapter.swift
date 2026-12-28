//
//  CoverageAdapter.swift
//  SwiftStatsCore
//
//  The coverage collector (M5, PRD §7.8). It runs only when asked for with
//  `scan --coverage`, never in `backfill` or in `diff`'s exports, since it
//  builds and runs the package's tests: minutes on a real package. It uses
//  the toolchain of the `swift` it resolves (`collectors.coverage.path`,
//  else PATH), building with Swift Build (`--build-system swiftbuild`) in
//  `<package>/.swiftstats/coverage-build`, which persists between runs,
//  and `collectors.coverage.arguments` may add `--skip <regex>` pairs to
//  `swift test`. It leaves `Package.resolved` as it found it. Failing tests
//  don't fail it: it merges the test processes' profiles itself, leaving
//  out those of a program the tests started or a dynamic library they
//  loaded, as its reason says. It fails when the toolchain doesn't accept
//  `--build-system swiftbuild`, when the build fails, when there is no test
//  bundle or one that is no test target of the package as the toolchain's
//  own `swift package describe` gives it, when a bundle's XCTest or Swift
//  Testing process wrote no profile (it crashed or was killed), or when the
//  export isn't one SwiftStats reads (a file's segments out of order among
//  them, named with the package redacted where the path lies in it); the
//  scan maps the export it decodes.
//

import Foundation

/// The coverage collector's name, statuses, options and run.
enum CoverageAdapter {
    /// The collector's name in a snapshot.
    static let name = "coverage"
    /// Why a scan that didn't ask for coverage skipped it.
    static let notRequestedReason = "not requested; scan --coverage runs it"
    /// The build directory's name, in the package's `.swiftstats`.
    static let buildDirectory = "coverage-build"
    /// The first option: how the tests run, with the build system and the
    /// build directory as the package sees it.
    static let invocation =
        "swift test --build-system swiftbuild --enable-code-coverage --scratch-path .swiftstats/coverage-build"

    /// What the reason says when a program the tests started, or a dynamic
    /// library they loaded, wrote profiles. What only it ran has no data
    /// when no test bundle links it.
    static let programsNote = "a program the tests started, or a dynamic library they loaded, wrote coverage of its "
        + "own, which isn't counted, so what only it ran reads as not run, or has no data"

    /// The build identity of a run whose `swift` prints `versionLine`
    /// first for `--version`: the toolchain is the tool, as for the
    /// dependency graph.
    static func identity(versionLine: String) -> String {
        "swift:\(versionLine)"
    }

    /// The options of a run on the package at `root` whose `swift test`
    /// gets `arguments`, before its tools are known: how the tests run,
    /// the arguments verbatim and the toolchain pin.
    static func options(arguments: [String], root: URL) -> [String] {
        [
            invocation,
            "arguments: " + (arguments.isEmpty ? "none" : arguments.joined(separator: " ")),
            SwiftInferCopy.toolchainOption(root: root)
        ]
    }

    /// Runs the tests of the package at `root` with coverage, using the
    /// toolchain `swift` resolves to there, with `arguments` added to
    /// `swift test`; `locator` finds `xcrun` when the toolchain lacks the
    /// LLVM tools, and `opening` opens the index store the build writes.
    /// `coverage.lock` is taken after the toolchain is found and held until
    /// the export has been read; the run fails when another scan, or what a
    /// killed one left running, holds it, or when an earlier scan's compile
    /// jobs or tests still work in the build directory (`StepLock`).
    static func run(
        swift: URL,
        root: URL,
        arguments: [String],
        locator: ToolLocator,
        opening: @escaping CoverageIndex.Opening
    ) -> CoverageRun {
        let initial = options(arguments: arguments, root: root)
        var toolchain: CoverageToolchain?
        var lock: StepLock?
        defer { lock?.release() }
        let (outcome, milliseconds) = Stopwatch.time {
            Result {
                let directory = try StoreLocation.ignoreDirectory(packageRoot: root)
                let build = directory.appendingPathComponent(buildDirectory)
                let found = try CoverageToolchain.discover(
                    swift: swift,
                    command: CoverageCommand(root: root, build: build, toolchain: nil, lock: nil),
                    locator: locator
                )
                toolchain = found
                let taken = try StepLock(.coverage, in: directory)
                lock = taken
                try taken.expectNoLeftovers(in: build)
                let command = CoverageCommand(root: root, build: build, toolchain: found.directory, lock: taken)
                let profiles = try CoverageSession(
                    toolchain: found,
                    arguments: arguments,
                    command: command,
                    opening: opening
                ).collect()
                return (profiles, try readExport(profiles.export, command: command))
            }
        }
        let known = initial + (toolchain?.options ?? [])
        switch outcome {
        case let .success((profiles, export)):
            return CoverageRun(
                status: ranStatus(profiles, version: toolchain?.covVersion, options: known),
                executable: toolchain?.swift,
                identity: toolchain.map { identity(versionLine: $0.swiftVersion) },
                milliseconds: milliseconds,
                profiles: profiles,
                export: export
            )

        case .failure(let error):
            let reason = (error as? CoverageFailure)?.description
                ?? SwiftInferTargetRun.reason(for: error, replacing: [(root, CoverageCommand.packagePlaceholder)])
            return CoverageRun(
                status: CollectorStatus(name: name, state: .failed, version: nil, reason: reason, options: known),
                executable: toolchain?.swift ?? swift,
                identity: toolchain.map { identity(versionLine: $0.swiftVersion) },
                milliseconds: milliseconds,
                profiles: nil,
                export: nil
            )
        }
    }

    /// The status of a run that left `profiles`, passing or not, whose
    /// `llvm-cov` is `version` and whose options begin with `options`.
    private static func ranStatus(
        _ profiles: CoverageProfiles,
        version: String?,
        options: [String]
    ) -> CollectorStatus {
        let passed = profiles.testStatus == 0
        return CollectorStatus(
            name: name,
            state: .ran,
            version: version,
            reason: ranReason(profiles),
            options: options + [
                "tests: " + (passed ? "passed" : "failing"),
                "map: " + CoverageMapper.rule
            ] + profiles.index.options
        )
    }

    /// The export at `url`; a reason naming one of the export's files
    /// names it by its real path with `command`'s directories redacted by
    /// components, since the file may lie in a folder beside the package
    /// whose name is the package's followed by more (`PkgKit`, `Pkg.old`).
    private static func readExport(_ url: URL, command: CoverageCommand) throws -> CoverageExport {
        try CoverageExport.read(url) { PathSpellings.redactedPath($0, replacing: command.replacements) }
    }

    /// What the reader of a run that left `profiles` should know: that its
    /// tests failed, that a program's or a dynamic library's profiles were
    /// left out, or both; nil when neither.
    private static func ranReason(_ profiles: CoverageProfiles) -> String? {
        let failing = profiles.testStatus == 0 ? nil : failingReason(
            status: profiles.testStatus,
            failed: profiles.failedTests,
            hasExtraProfiles: profiles.hasExtraProfiles
        )
        guard profiles.hasProgramProfiles else {
            return failing
        }
        return (failing ?? "tests passed") + "; " + programsNote
    }

    /// Why a run whose tests failed still ran, `failed` among them and
    /// `swift test` exiting with `status`: its coverage comes from the test
    /// processes' profiles, which may miss a process that crashed after an
    /// exit test's child wrote a profile in its name (`hasExtraProfiles`).
    static func failingReason(status: Int32, failed: FailedTests, hasExtraProfiles: Bool) -> String {
        "tests failing (swift test exited \(status))" + failed.note
            + "; coverage merged from the test processes' profiles"
            + (hasExtraProfiles
                ? "; a test process may have crashed after an exit test, so coverage may be incomplete"
                : "")
    }
}
