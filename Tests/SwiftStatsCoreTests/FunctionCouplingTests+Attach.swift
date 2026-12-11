//
//  FunctionCouplingTests+Attach.swift
//  SwiftStatsCoreTests
//
//  The coupling mapper driven through the join (M7b, design §2.1–§2.2,
//  §3.7; step 3's review): a record SwiftCodeMetrics leaves at
//  `needs_module_pass` after the module pass gets no coupling and a
//  warning, listed after the join's own warnings, by file, line and
//  message; and a subscript placed through its accessors takes the
//  accessor's parameter kinds, each count its own, which no fixture's
//  subscript has (theirs are all 0). The `needs_module_pass` records are
//  the file pass's own, put in the module pass's place. SwiftCodeMetrics'
//  statuses and receiver kinds are closed enums, so an unknown one can't
//  reach the join; its words and order are pinned on the mapper itself
//  (`FunctionCouplingTests+Mapping.swift`). This file imports
//  SwiftCodeMetrics, so it spells none of the four names both modules
//  declare.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

extension FunctionCouplingTests {
    @Test("a record left at needs_module_pass gets no coupling and warns after the join's warnings")
    func needsModulePassThroughJoin() throws {
        let records = "func beta() {}; func alpha() {}\nfunc gamma() {}\nfunc delta() {}\nfunc omega() {}\n"
        let walked = "func beta() {}; func alpha() {}\nfunc gamma() {}\nfunc delta() {}\n\nfunc extra() {}\n"
        let inputs = SyntaxWalkHarness.single(walked)
        let syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let parsed = try #require(inputs.parsedByTarget.first?.first)
        let filePass = SwiftCodeMetrics.analyzeFile(
            SourceFileInput(path: parsed.path, tree: parsed.tree),
            module: "Lib",
            options: SyntaxWalk.options(ignoresCaseStatements: false)
        )
        let module = try #require(syntax.modules.first)
        var analysis = module.analysis
        // beta, alpha, delta and the unjoined extra keep the file pass's
        // status; gamma keeps the module pass's values.
        for index in [0, 1, 3, 4] {
            analysis.functions[index] = filePass.functions[index]
        }
        let left = ModuleSyntax(
            module: module.module,
            c99: module.c99,
            isTest: module.isTest,
            files: module.files,
            hasCoupling: true,
            analysis: analysis
        )
        let leftSyntax = PackageSyntax(modules: [left], package: syntax.package, warnings: [])
        let files = inputs.parsedByTarget[0].map { (module: "Lib", file: $0) }
        let joined = SyntaxRecordJoin.join(CollectorHarness.collect(records), syntax: leftSyntax, files: files)
        let file = "Sources/Lib/File.swift"
        let prefix = "SwiftCodeMetrics left Lib::func "
        let tail = "() at needs_module_pass after the module pass"
        let statuses = ["needs_module_pass", "needs_module_pass", "computed", "needs_module_pass", "needs_module_pass"]

        #expect(analysis.functions.map(\.name) == ["beta()", "alpha()", "gamma()", "delta()", "extra()"])
        #expect(analysis.functions.map(\.couplingStatus.rawValue) == statuses)
        #expect(joined.records.map(\.name) == ["beta", "alpha", "gamma", "delta", "omega"])
        #expect(joined.records.map { $0.complexity != nil } == [true, true, true, true, false])
        #expect(joined.records.map(\.coupling?.status) == [nil, nil, .computed, nil, nil])
        #expect(joined.warnings == [
            ScanWarning(file: file, message: "no complexity score for Lib::func omega()"),
            ScanWarning(
                file: file,
                message: "complexity of extra() at line 5 (inside a macro's arguments?) joins no record"
            ),
            // Line 1's two by message, then line 3's.
            ScanWarning(file: file, message: prefix + "alpha" + tail),
            ScanWarning(file: file, message: prefix + "beta" + tail),
            ScanWarning(file: file, message: prefix + "delta" + tail)
        ])
    }

    @Test("a subscript placed through its accessors takes the accessor's parameter kinds, each its own")
    func placedParameterKinds() throws {
        let source = """
        struct Table {
            subscript(
                key: String = "",
                count: Int = 0,
                fallback: @escaping () -> Int = { 0 },
                check: (Int) -> Bool,
                map: (Int) -> Int,
                reduce: (Int, Int) -> Int,
                rest: Int...,
                more: Int...
            ) -> Int {
                get { count }
                set { _ = newValue }
            }
        }

        """
        let inputs = SyntaxWalkHarness.single(source)
        let syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let files = inputs.parsedByTarget[0].map { (module: "Lib", file: $0) }
        let joined = SyntaxRecordJoin.join(CollectorHarness.collect(source), syntax: syntax, files: files)
        let placed = try #require(joined.records.first { $0.kind == .subscriptDeclaration })
        let accessors = joined.records.filter { $0.kind == .accessor }
        let expected = ParameterKinds(defaulted: 3, variadic: 2, inOut: 0, closure: 4, escapingClosure: 1)

        #expect(placed.coupling == FunctionCoupling(status: .placed, fanOut: nil, parameters: expected, common: nil))
        #expect(placed.parameterCount == 8)
        #expect(accessors.count == 2)
        #expect(accessors.allSatisfy { $0.parentKey == placed.key })
        #expect(accessors.allSatisfy { $0.coupling?.status == .computed && $0.coupling?.parameters == nil })
        #expect(joined.warnings.isEmpty)
    }
}
