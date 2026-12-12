//
//  SyntaxPathsPBT+WalkChecks.swift
//  SwiftStatsCoreTests
//
//  The subject and the shared check of `oneCallPathIsTheWalk` (M7b PBT
//  round 2, R2.4). The subject is the walk a scan runs (`SyntaxWalk`'s
//  reducing `run`, its file passes on every core), given targets as
//  `TargetResolver` resolves them, files parsed as a scan parses them,
//  `ModuleNames` and the table its `PlatformTableSource` gives, the
//  targets and each target's files handed over in reverse. The oracle
//  is SwiftCodeMetrics' one-call path over the same texts, set up from the
//  description alone, as the checker's probe does (design §10.2): targets
//  by name in code point order and files by `NFC.precedes`, code points
//  breaking ties (§1.3), each parsed with SwiftParser and passed to
//  `analyzeModule(_:options:platformTable:)` in a `ModuleInput` under the
//  target's C99 name, then `analyzePackage`; the options set and the table
//  decoded here; each file's record count from its own file pass (§1.3
//  item 3); and the slim analysis the walk keeps is §1.3 item 5's.
//

import Foundation
import SwiftCodeMetrics
import SwiftParser
@testable import SwiftStatsCore
import Testing

extension SyntaxPathsPBT {
    /// One file of a target: its path from the package root and its text.
    struct OneCallFile: Sendable {
        /// The path, relative to the package root.
        let path: String
        /// The text.
        let source: String
    }

    /// One target as the one-call path is given it, from the description.
    struct OneCallTarget: Sendable {
        /// The target's name.
        let name: String
        /// Its C99 module name, as the description gives it.
        let c99: String
        /// Whether it is a test target.
        let isTest: Bool
        /// Its files, in no particular order.
        let files: [OneCallFile]
    }

    /// What the walk is given: as a scan gives it.
    struct WalkInputs {
        /// The targets, each with its parsed files.
        let targets: [(target: TargetSummary, files: [ParsedFile])]
        /// The package's module names.
        let names: ModuleNames
    }

    /// What the walk gave: each module as it was handed to the reduction,
    /// whole, and the walk's result.
    struct Walked {
        /// The modules handed to the reduction, in walk order.
        let handed: [ModuleSyntax]
        /// The walk's result.
        let syntax: PackageSyntax
    }

    /// What the one-call path gives for one target.
    struct OneCallModule {
        /// The target.
        let target: OneCallTarget
        /// Its files' paths in the walk's stated order.
        let paths: [String]
        /// Each file's record range, counted from its own file pass.
        let records: [Range<Int>]
        /// The module analysis.
        let analysis: ModuleAnalysis
    }

    /// How many bytes an issue shows before the first that differs.
    static let bytesBefore = 40
    /// How many it shows from the first that differs.
    static let bytesFrom = 80

    /// The Coupling fixture's trimmed platform table, decoded here with
    /// `JSONDecoder`, as SwiftCodeMetrics decodes its own; nil when it
    /// can't be read.
    static let oneCallTable: PlatformTable? = {
        let file = RecordedFixture.coupling.directory.appendingPathComponent("PlatformTable.json")
        return (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PlatformTable.self, from: $0) }
    }()

    /// The targets of `draft` as its description and files give them: the
    /// held targets, each with its literal C99 name (`c99Names`), test
    /// flag, folder and files' texts.
    static func oneCallTargets(of draft: SyntaxModuleDraft) -> [OneCallTarget] {
        let texts = draft.files
        return (0..<draft.targetCount).map { target in
            let name = SyntaxModuleDraft.targetNames[target]
            let folder = (draft.isTest(target) ? "Tests/" : "Sources/") + name
            return OneCallTarget(
                name: name,
                c99: SyntaxModuleDraft.c99Names[target],
                isTest: draft.isTest(target),
                files: (texts[name] ?? []).map { OneCallFile(path: folder + "/" + $0.name, source: $0.source) }
            )
        }
    }

    /// The walk's inputs for a package described as `described` whose
    /// files' texts `targets` holds, as a scan sets them up: targets
    /// resolved, files parsed from their bytes, module names from the
    /// description.
    static func walkInputs(described: [DescribedTarget], targets: [OneCallTarget]) -> WalkInputs {
        let texts = Dictionary(
            targets.flatMap(\.files).map { (Array($0.path.unicodeScalars), $0.source) }
        ) { first, _ in first }
        let resolved = TargetResolver.resolve(DescribedPackage(name: "Probe", targets: described))
        return WalkInputs(
            targets: resolved.map { target in
                let files = target.files.compactMap { path in
                    texts[Array(path.unicodeScalars)].flatMap { SourceDecoding.parsedFile(Data($0.utf8), path: path) }
                }
                return (target: target, files: files)
            },
            names: ModuleNames(targets: described)
        )
    }

    /// The subject: the walk a scan runs over `inputs`, with SwiftLint's
    /// setting `ignoresCaseStatements` and the table `table`'s source
    /// gives, each module it hands its reduction kept. It is handed the
    /// targets, and each target's files, in the reverse of their order in
    /// `inputs`, so a walk that kept the order it was given, as resolved,
    /// shows here and not only in `walkIsOrderFree`.
    static func walked(_ inputs: WalkInputs, ignoresCaseStatements: Bool) -> Walked {
        var handed: [ModuleSyntax] = []
        let reversed = inputs.targets.reversed().map { target, files in
            (target: target, files: Array(files.reversed()))
        }
        let syntax = SyntaxWalk.run(
            reversed,
            names: inputs.names,
            options: SyntaxWalk.options(ignoresCaseStatements: ignoresCaseStatements),
            table: PlatformTableLocator.locate(Self.table).table
        ) { handed.append($0) }
        return Walked(handed: handed, syntax: syntax)
    }

    /// Whether `lhs` precedes `rhs` by Unicode code points.
    static func codePointsPrecede(_ lhs: String, _ rhs: String) -> Bool {
        lhs.unicodeScalars.map(\.value).lexicographicallyPrecedes(rhs.unicodeScalars.map(\.value))
    }

    /// Whether path `lhs` precedes `rhs` in the walk's stated order: NFC
    /// bytes, code points breaking ties (design §1.3).
    static func filePrecedes(_ lhs: String, _ rhs: String) -> Bool {
        if NFC.precedes(lhs, rhs) {
            return true
        }
        return NFC.precedes(rhs, lhs) == false && codePointsPrecede(lhs, rhs)
    }

    /// SwiftCodeMetrics' one-call path over `targets` with the setting
    /// `ignoresCaseStatements` and `table`: each module, targets by name
    /// in code point order, and the package pass over them in that order.
    static func oneCallPath(
        _ targets: [OneCallTarget],
        ignoresCaseStatements: Bool,
        table: PlatformTable
    ) -> (modules: [OneCallModule], package: PackageAnalysis) {
        var options = MetricsOptions()
        options.complexity.swiftLintIgnoresCaseStatements = ignoresCaseStatements
        let modules = targets.sorted { codePointsPrecede($0.name, $1.name) }.map { target in
            let files = target.files.sorted { filePrecedes($0.path, $1.path) }
            let inputs = files.map { SourceFileInput(path: $0.path, tree: Parser.parse(source: $0.source)) }
            let module = ModuleInput(name: target.c99, files: inputs, isTest: target.isTest)
            let analysis = SwiftCodeMetrics.analyzeModule(module, options: options, platformTable: table)
            var records: [Range<Int>] = []
            for input in inputs {
                let start = records.last?.upperBound ?? 0
                let count = SwiftCodeMetrics.analyzeFile(input, module: target.c99, options: options).functions.count
                records.append(start ..< start + count)
            }
            return OneCallModule(target: target, paths: files.map(\.path), records: records, analysis: analysis)
        }
        return (modules, SwiftCodeMetrics.analyzePackage(modules.map(\.analysis)))
    }

    /// `analysis` as the package pass reads it (design §1.3 item 5): its
    /// functions, types, edges, cycles and unresolved extensions emptied.
    static func slim(_ analysis: ModuleAnalysis) -> ModuleAnalysis {
        var slim = analysis
        slim.functions = []
        slim.types = []
        slim.typeEdges = []
        slim.typeCycles = []
        slim.unresolvedExtensions = []
        return slim
    }

    /// `value` encoded with sorted keys; empty when it can't be encoded.
    static func encoded(_ value: some Encodable) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(value)) ?? Data()
    }

    /// Whether `walked` is the one-call path's over `targets` with the
    /// setting `ignoresCaseStatements`, one issue recorded per part that
    /// isn't: the modules handed to the reduction, in order, each with the
    /// target's names, test flag, files, record ranges and coupling flag,
    /// and the one-call analysis's bytes; the modules kept, the same with
    /// the analysis slimmed; the package pass's bytes; and no warning.
    static func checkWalk(_ walked: Walked, against targets: [OneCallTarget], ignoresCaseStatements: Bool) -> Bool {
        guard let table = oneCallTable else {
            Issue.record("the one-call path's platform table couldn't be decoded")
            return false
        }
        let expected = oneCallPath(targets, ignoresCaseStatements: ignoresCaseStatements, table: table)
        var holds = true
        let names = expected.modules.map(\.target.name)
        if walked.handed.map(\.module) != names || walked.syntax.modules.map(\.module) != names {
            Issue.record("""
            the walk handed \(walked.handed.map(\.module)) and kept \(walked.syntax.modules.map(\.module)); \
            the one-call path walks \(names)
            """)
            holds = false
        }
        for (module, want) in zip(walked.handed, expected.modules) {
            holds = checkModule(module, against: want, analysis: want.analysis, stage: "handed") && holds
        }
        for (module, want) in zip(walked.syntax.modules, expected.modules) {
            holds = checkModule(module, against: want, analysis: slim(want.analysis), stage: "kept") && holds
        }
        holds = checkBytes(encoded(walked.syntax.package), encoded(expected.package), what: "the package pass") && holds
        if walked.syntax.warnings.isEmpty == false {
            Issue.record("the walk warned: \(walked.syntax.warnings.map(\.message))")
            holds = false
        }
        return holds
    }

    /// Whether `module` has `want`'s target's names and test flag, its
    /// files in order (by Unicode scalars) with their record ranges, its
    /// coupling, and `analysis`'s bytes.
    static func checkModule(
        _ module: ModuleSyntax,
        against want: OneCallModule,
        analysis: ModuleAnalysis,
        stage: String
    ) -> Bool {
        let target = want.target
        let paths = module.files.map(\.path)
        let scalars = { (texts: [String]) in texts.map { Array($0.unicodeScalars) } }
        let ranges = module.files.map(\.records)
        let fields = [
            (module.c99 == target.c99, "C99 name \(module.c99), not \(target.c99)"),
            (module.isTest == target.isTest, "test flag \(module.isTest), not \(target.isTest)"),
            (scalars(paths) == scalars(want.paths), "files \(paths), not \(want.paths)"),
            (ranges == want.records, "records \(ranges), not \(want.records)"),
            (module.hasCoupling, "no coupling")
        ]
        var holds = true
        for (agrees, message) in fields where agrees == false {
            Issue.record("\(stage) \(target.name): \(message)")
            holds = false
        }
        return checkBytes(encoded(module.analysis), encoded(analysis), what: "\(stage) \(target.name)'s analysis")
            && holds
    }

    /// Whether `walk`'s bytes are `oneCall`'s, recording an issue showing
    /// where they part when not.
    static func checkBytes(_ walk: Data, _ oneCall: Data, what: String) -> Bool {
        checkBytes(walk, oneCall, what: what, oracle: "the one-call path's")
    }

    /// Whether `walk`'s bytes are `oneCall`'s, recording an issue showing
    /// where they part from `oracle`'s when not.
    static func checkBytes(_ walk: Data, _ oneCall: Data, what: String, oracle: String) -> Bool {
        guard walk != oneCall else {
            return true
        }
        let walkBytes = [UInt8](walk)
        let oneCallBytes = [UInt8](oneCall)
        let common = zip(walkBytes, oneCallBytes).prefix { $0 == $1 }.count
        let start = max(0, common - bytesBefore)
        let excerpt = { (bytes: [UInt8]) in
            String(bytes: bytes[min(start, bytes.count) ..< min(common + bytesFrom, bytes.count)], encoding: .utf8)
                ?? "(not UTF-8 here)"
        }
        Issue.record("""
        \(what) differs from \(oracle) at byte \(common) of \(walkBytes.count) / \(oneCallBytes.count): \
        this …\(excerpt(walkBytes))…, \(oracle) …\(excerpt(oneCallBytes))…
        """)
        return false
    }
}
