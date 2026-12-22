import Foundation
import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// The coverage run's `--skip` regexes, from `collectors.coverage.arguments`
/// to the tests per public function a scan counts (M5), and what Swift
/// Testing matches them against.
@Suite("Coverage skips")
struct CoverageSkipTests {
    /// A library function every test calls, its body's braces on lines 1 to 3.
    private static let library = """
        public func compute() -> Int {
            1
        }

        """

    /// Two tests calling `compute()`, the first tagged `fast`.
    private static let tests = """
        import Testing

        extension Tag {
            @Tag static var fast: Self
        }

        @Test(.tags(.fast)) func fast() { #expect(compute() == 1) }
        @Test func slowCompute() { #expect(compute() == 1) }

        """

    /// The real path of `url`.
    private static func realPath(_ url: URL) -> String {
        guard let resolved = realpath(url.path, nil) else {
            return url.path
        }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// The tests a scan links to `compute()` when the configuration's
    /// coverage arguments are `arguments`, from an export whose one entry
    /// `LibTests` ran.
    private static func linkedTests(arguments: [String]) throws -> Int? {
        try linkedTests(arguments: arguments, tests: tests)
    }

    /// The same, the test file holding `tests`.
    private static func linkedTests(arguments: [String], tests: String) throws -> Int? {
        let package = try TemporaryPackage([
            "Sources/Lib/Lib.swift": library,
            "Tests/LibTests/LibTests.swift": tests
        ])
        defer { package.remove() }
        let targets = TargetResolver.resolve(try package.describer.describePackage(at: package.root))
        let measured = PackageScanner.measure(targets, root: package.root, configuration: SwiftStatsConfiguration())
        let root = realPath(package.root)
        let text = #"{"data":[{"files":[{"filename":"\#(root)/Sources/Lib/Lib.swift","segments":[]}],"#
            + #""functions":[{"name":"compute","count":1,"filenames":["\#(root)/Sources/Lib/Lib.swift"],"#
            + #""regions":[[1,30,3,2,1,0,0,0]]}]}],"type":"llvm.coverage.json.export","version":"3.0.1"}"#
        let run = CoverageRun(
            status: CollectorStatus(name: CoverageAdapter.name, state: .ran, version: nil, reason: nil, options: []),
            executable: nil,
            identity: nil,
            milliseconds: 0,
            profiles: CoverageProfiles(
                export: URL(fileURLWithPath: "/dev/null"),
                bundles: ["LibTests"],
                testStatus: 0,
                hasExtraProfiles: false,
                counts: ["LibTests": ["compute": 1]]
            ),
            export: try CoverageExport.decode(Data(text.utf8))
        )
        let configuration = SwiftStatsConfiguration(
            excluded: [],
            generated: GeneratedCode.defaultGlobs,
            collectors: [CoverageAdapter.name: CollectorSettings(enabled: true, path: nil, arguments: arguments)],
            store: nil,
            history: .standard,
            signals: SignalThresholds(),
            unusedKeys: [],
            source: nil
        )
        let mapped = PackageScanner.coverage(
            of: run,
            measured: measured,
            targets: targets,
            configuration: configuration,
            root: package.root
        )
        return mapped.report?.records.first { $0.key == "Lib::func compute() -> Int" }?.linkedTests
    }

    @Test("the regexes of `collectors.coverage.arguments` are those after each `--skip`, in order")
    func patterns() {
        #expect(CoverageArguments.skipPatterns(in: ["--skip", "A", "--skip", "B|C"]) == ["A", "B|C"])
        #expect(CoverageArguments.skipPatterns(in: []).isEmpty)
    }

    @Test("a scan leaves out the tests its coverage arguments' `--skip` regexes match")
    func scanSkips() throws {
        #expect(try Self.linkedTests(arguments: []) == 2)
        #expect(try Self.linkedTests(arguments: ["--skip", "slow"]) == 1)
        #expect(try Self.linkedTests(arguments: ["--skip", "fast", "--skip", "slow"]) == 0)
    }

    @Test("""
        a scan reads a `--skip` regex with a leading `tag:` or `id:`, or in backticks, as one plain ID regex, as \
        Xcode 27.2's `swift test` does, so none of them leaves a test out, `tag:fast` not even the test tagged `fast`
        """)
    func scanPlainRegexes() throws {
        #expect(try Self.linkedTests(arguments: ["--skip", "id:slow"]) == 2)
        #expect(try Self.linkedTests(arguments: ["--skip", "`slow`"]) == 2)
        #expect(try Self.linkedTests(arguments: ["--skip", "tag:fast"]) == 2)
        #expect(try Self.linkedTests(arguments: ["--skip", "id:fast", "--skip", "slow"]) == 1)
    }

    @Test("""
        a type's name or a label is written in a Swift Testing ID in backticks unless it is one identifier or \
        keyword; a function's name unless it may follow a `.` bare, so `init` keeps them
        """)
    func writtenNames() {
        #expect(TestSkipFilter.written("Plain") == "Plain")
        #expect(TestSkipFilter.written("café") == "café")
        #expect(TestSkipFilter.written("class") == "class")
        #expect(TestSkipFilter.written("init") == "init")
        #expect(TestSkipFilter.written("Odd Suite") == "`Odd Suite`")
        #expect(TestSkipFilter.written("9lives") == "`9lives`")
        #expect(TestSkipFilter.written("a+b") == "`a+b`")
        #expect(TestSkipFilter.writtenFunction("needless") == "needless")
        #expect(TestSkipFilter.writtenFunction("default") == "default")
        #expect(TestSkipFilter.writtenFunction("Type") == "Type")
        #expect(TestSkipFilter.writtenFunction("init") == "`init`")
        #expect(TestSkipFilter.writtenFunction("Self") == "`Self`")
        #expect(TestSkipFilter.writtenFunction("two words") == "`two words`")
        #expect(TestSkipFilter.writtenFunction("1st") == "`1st`")
    }

    @Test("""
        a Swift Testing test's location is its `@Test` attribute's name; a `@Suite` type is found by its path, \
        extensions included, whatever its traits
        """)
    func identity() throws {
        let source = """
            @Suite(.tags(.slow)) struct Outer {
                struct Middle {}
            }
            extension Outer.Middle {
                @Suite(.tags(Tag.fast)) struct Inner {
                    @available(macOS 15, *)
                    @Test(.tags(.Speed.quick), .serialized) func check() {}
                }
            }
            """
        let tree = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: "Check.swift", tree: tree)
        let finder = FunctionFinder(viewMode: .sourceAccurate)
        finder.walk(tree)
        let function = try #require(finder.found.first)

        let identity = try #require(SwiftTestingIdentity(function) { node in
            let location = converter.location(for: node.positionAfterSkippingLeadingTrivia)
            return (location.line, location.column)
        })

        #expect(identity.line == 7)
        #expect(identity.column == 10)
        #expect(finder.suites == [["Outer"], ["Outer", "Middle", "Inner"]])
    }

    /// Each pair is a parameter and its label as `swift test list` (Xcode
    /// 27.2) writes the test's ID.
    @Test(
        "a label keeps the backticks it is written with only where it can't follow a `.` bare",
        arguments: [
            ("`init` x: Int", "`init`"), ("init x: Int", "init"), ("`self` x: Int", "`self`"),
            ("self x: Int", "self"), ("`Self` x: Int", "`Self`"), ("Self x: Int", "Self"),
            ("`init`: Int", "`init`"), ("`default` x: Int", "default"), ("default x: Int", "default"),
            ("`plain` x: Int", "plain"), ("`two words` x: Int", "`two words`"), ("`1x` x: Int", "`1x`"),
            ("_ x: Int", "_"), ("`_` x: Int", "`_`"), ("`Type` x: Int", "Type"), ("`super` x: Int", "super")
        ]
    )
    func escapedLabels(parameter: String, label: String) throws {
        let finder = FunctionFinder(viewMode: .sourceAccurate)
        finder.walk(Parser.parse(source: "@Test(arguments: [1]) func check(\(parameter)) {}"))
        let function = try #require(finder.found.first)

        #expect(SwiftTestingIdentity(function) { _ in (1, 1) }?.labels == [label])
    }

    @Test("a scan leaves out a test whose label in backticks a `--skip` regex names, and keeps one it can't match")
    func scanEscapedLabels() throws {
        let source = """
            import Testing
            @testable import Lib
            @Test(arguments: [1]) func one(`init` value: Int) { _ = compute() }
            @Test(arguments: [1]) func two(init value: Int) { _ = compute() }
            """

        #expect(try Self.linkedTests(arguments: [], tests: source) == 2)
        #expect(try Self.linkedTests(arguments: ["--skip", "`init`:"], tests: source) == 1)
        #expect(try Self.linkedTests(arguments: ["--skip", #"\(init:"#], tests: source) == 1)
    }
}
