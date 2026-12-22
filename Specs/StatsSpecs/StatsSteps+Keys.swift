import Gherkin
@testable import SwiftStatsCore
import SwiftSyntax

/// Function keys (PRD §6.1), and the Swift files other areas read too.
extension StatsSteps {
    /// Defines the steps about Swift files and their functions' keys.
    static func defineKeySteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the file {word} of module {word}:") { world, context in
            let names = context.arguments.map(\.text)
            try world.write(context.docString().content, to: names[0], module: names[1])
        }
        try registry.define("SwiftStats collects the functions") { world, _ in
            world.functions = try world.collectFunctions()
        }
        try registry.define("the key is {string}") { world, context in
            let keys = try world.require(world.functions).keys
            try expectEqual(rows: keys.map { [$0] }, [[text(context)]], what: "The keys")
        }
        try registry.define("the keys are:") { world, context in
            let keys = try world.require(world.functions).keys
            let expected = try context.dataTable().singleColumn()
            try expectEqual(rows: keys.map { [$0] }, expected.map { [$0] }, what: "The keys")
        }
        try registry.define("there are no keys") { world, _ in
            let keys = try world.require(world.functions).keys
            try expectEqual(rows: keys.map { [$0] }, [], what: "The keys")
        }
    }
}

extension StatsWorld {
    /// Adds a file holding `text` and a final newline, as an editor saves
    /// it. Code that doesn't parse fails the step: the parser would repair
    /// it, and SwiftStats would measure the repaired code, not the code the
    /// scenario shows.
    func write(_ text: String, to path: String, module: String) throws {
        let source = text.isEmpty ? "" : text + "\n"
        try expect(
            SourceDecoding.parse(source).hasError == false,
            "\(path) doesn't parse, so SwiftStats would read a repaired version of it."
        )
        try expect(files.contains { $0.path == path } == false, "\(path) is written twice.")
        files.append(SwiftFile(path: path, module: module, source: source))
    }

    /// The function records of every file, in the order written, each file's
    /// in the order of the file, with keys that two share told apart as a
    /// scan does.
    func collectFunctions() throws -> Functions {
        let records = try requireFiles().flatMap { file in
            let tree = SourceDecoding.parse(file.source)
            return FunctionCollector.collect(tree, context: FileContext(
                module: file.module,
                file: file.path,
                isTestTarget: false,
                testCaseClasses: [],
                converter: SourceLocationConverter(fileName: file.path, tree: tree),
                firstLineColumnOffset: 0
            ))
        }
        return Functions(records: KeyCollisions.resolve(records).records)
    }

    /// The scenario's files, or a failure when it wrote none.
    func requireFiles() throws -> [SwiftFile] {
        try expect(files.isEmpty == false, "No Swift file yet: \"Given the file … of module …:\" comes first.")
        return files
    }
}
