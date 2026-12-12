//
//  SyntaxPathsPBT+WalkExamples.swift
//  SwiftStatsCoreTests
//
//  The named examples of `oneCallPathIsTheWalk` (M7b PBT round 2, R2.4),
//  each a walk passed to the property's shared check: the Coupling
//  fixture, its C99 names as its recorded description gives them and
//  `ignores_case_statements` set, so its switch scores by the setting; the
//  AllKinds fixture, whose target names are their own C99 names; and a
//  target holding `Ze\u{301}ro.swift` (NFD) beside `Zf.swift`, which the
//  walk takes in NFC order, `Zf.swift` first, though their raw bytes order
//  them the other way. The fixtures' texts are the ones the scan decoded
//  (`SyntaxWalkHarness`), which the one-call path parses again.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SyntaxPathsPBT {
    /// The one-call targets of a fixture's walk inputs: each target's name,
    /// the C99 name `c99` gives it, its test flag as described, and the
    /// texts the scan decoded.
    static func oneCallTargets(
        of inputs: SyntaxWalkHarness.Inputs,
        c99: (String) -> String
    ) -> [OneCallTarget] {
        zip(inputs.targets, inputs.parsedByTarget).map { target, files in
            OneCallTarget(
                name: target.name,
                c99: c99(target.name),
                isTest: target.type == "test",
                files: files.map { OneCallFile(path: $0.path, source: $0.source) }
            )
        }
    }

    /// The walk over a fixture's inputs, as `walked(_:ignoresCaseStatements:)`
    /// takes them.
    static func walkInputs(of inputs: SyntaxWalkHarness.Inputs) -> WalkInputs {
        WalkInputs(targets: Array(zip(inputs.targets, inputs.parsedByTarget)), names: inputs.names)
    }

    @Test("the Coupling fixture's walk is the one-call path's, its C99 names from its description")
    func couplingFixtureIsTheOneCallPath() throws {
        let inputs = try SyntaxWalkHarness.coupling()
        let described = try JSONDecoder().decode(
            DescribedPackage.self,
            from: try RecordedFixture.coupling.data("describe.json")
        )
        let c99s = Dictionary(uniqueKeysWithValues: described.targets.map { ($0.name, $0.c99name) })
        let targets = Self.oneCallTargets(of: inputs) { c99s[$0] ?? $0 }
        let walked = Self.walked(Self.walkInputs(of: inputs), ignoresCaseStatements: true)
        let settings = walked.handed.map(\.analysis.options.complexity.swiftLintIgnoresCaseStatements)

        #expect(Self.checkWalk(walked, against: targets, ignoresCaseStatements: true))
        #expect(walked.handed.map(\.module) == [
            "CouplingCore", "CouplingCoreTests", "CouplingExt", "CouplingPlugin", "CouplingUI", "coupling-base",
            "coupling-tool"
        ])
        #expect(walked.handed.map(\.c99).suffix(2) == ["coupling_base", "coupling_tool"])
        #expect(settings.contains(false) == false)
    }

    @Test("the AllKinds fixture's walk is the one-call path's")
    func allKindsFixtureIsTheOneCallPath() throws {
        let inputs = try SyntaxWalkHarness.allKinds()
        // Each AllKinds target's name is an identifier, so its own C99 name.
        let targets = Self.oneCallTargets(of: inputs) { $0 }
        let walked = Self.walked(Self.walkInputs(of: inputs), ignoresCaseStatements: false)

        #expect(Self.checkWalk(walked, against: targets, ignoresCaseStatements: false))
        #expect(walked.handed.map(\.module) == ["AllKinds", "AllKindsTests", "Tool"])
        #expect(walked.handed.map(\.isTest) == [false, true, false])
    }

    @Test("a file named in NFD is walked in NFC order, after a sibling its raw bytes put it before")
    func nfdFileNameWalksInNFCOrder() {
        // `Ze\u{301}ro` before `Zf` by raw bytes (`e` < `f`), after it by
        // NFC (`f` < `\u{E9}`); each file imports a module and declares a
        // function, so both orders show in the analysis; `Zf.swift`'s
        // import sorts after the other by name, so only file order puts
        // it first.
        let zero = "Ze\u{301}ro.swift"
        let target = OneCallTarget(
            name: "Lib",
            c99: "Lib",
            isTest: false,
            files: [
                OneCallFile(path: "Sources/Lib/\(zero)", source: "import Darwin\n\nfunc zero() {}\n"),
                OneCallFile(path: "Sources/Lib/Zf.swift", source: "import Foundation\n\nfunc zf() {}\n")
            ]
        )
        let described = DescribedTarget(
            name: "Lib",
            type: "library",
            moduleType: "SwiftTarget",
            path: "Sources/Lib",
            sources: [zero, "Zf.swift"]
        )
        let walked = Self.walked(
            Self.walkInputs(described: [described], targets: [target]),
            ignoresCaseStatements: false
        )
        let module = walked.handed.first

        #expect(Self.checkWalk(walked, against: [target], ignoresCaseStatements: false))
        #expect(module?.files.map { Array($0.path.unicodeScalars) } == [
            Array("Sources/Lib/Zf.swift".unicodeScalars), Array("Sources/Lib/\(zero)".unicodeScalars)
        ])
        #expect(module?.files.map(\.records) == [0 ..< 1, 1 ..< 2])
        #expect(module?.analysis.imports.map(\.module) == ["Foundation", "Darwin"])
    }
}
