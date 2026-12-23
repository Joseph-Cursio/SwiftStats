//
//  TestInventory.swift
//  SwiftStatsCore
//
//  Builds the test inventory (PRD §7.8): a test record for every function
//  record whose role is `test`, from the facts of its declaration, joined
//  on file and start position as complexity scores are; and, kept out of
//  the records, what every test writes (M5, §7.11), what every test helper
//  writes (`TestReferences`), and each test target's properties
//  (`TestProperty`). A helper is a function or initialiser of a test
//  target that is no test, isn't nested in another record, whose body its
//  own is part of, and isn't declared in a closure outside every record (a
//  property's initial value, an attribute's argument), which nothing
//  outside the closure can call. Also kept out: each Swift Testing
//  test's identity and each target's `@Suite` types, which `--skip`
//  regexes match (`SwiftTestingIdentity`), where each one's traits are
//  written, and the typealiases each test target declares, which name the
//  types helpers are called on (`TestHelperExpansion`).
//

import SwiftSyntax

/// Builds test records.
enum TestInventory {
    /// The inventory and what is kept out of its records.
    struct Inventory {
        /// A test record for each test.
        let tests: [TestRecord]
        /// What each test writes, by test key.
        let references: [String: TestReferences]
        /// What each test helper writes, its body and parameter clause, by
        /// helper key.
        let helperReferences: [String: TestReferences]
        /// Each Swift Testing test's identity, by test key.
        let identities: [String: SwiftTestingIdentity]
        /// Where each Swift Testing test's traits and display name are
        /// written, by test key; a test without any is absent.
        let traits: [String: [SourceSpan]]
        /// The path's components of each type declared `@Suite`, by test
        /// target.
        let suites: [String: Set<[String]>]
        /// The simple names of the types each typealias of a test target
        /// names, by alias, by target.
        let aliases: [String: [String: Set<String>]]
        /// The properties of each test target, by target.
        let properties: [String: [TestProperty]]
    }

    /// What the test targets' files declare, by where each declaration
    /// starts (`joinKey`), or by target.
    private struct Declarations {
        /// Each function's test facts.
        var facts: [String: TestFacts] = [:]
        /// Each Swift Testing test's identity.
        var identities: [String: SwiftTestingIdentity] = [:]
        /// Where each Swift Testing test's traits are written.
        var traits: [String: [SourceSpan]] = [:]
        /// Each function and initialiser.
        var declarations: [String: Syntax] = [:]
        /// The simple names of the types each typealias names, by alias,
        /// by target.
        var aliases: [String: [String: Set<String>]] = [:]
        /// The path of each `@Suite` type, by target.
        var suites: [String: Set<[String]>] = [:]
        /// The properties, by target.
        var properties: [String: [TestProperty]] = [:]

        /// Adds what `file`, of the test target `module`, declares.
        mutating func add(_ file: ParsedFile, module: String) {
            let converter = SourceLocationConverter(fileName: file.path, tree: file.tree)
            let functions = FunctionFinder(viewMode: .sourceAccurate)
            functions.walk(file.tree)
            let location = { (node: Syntax) -> (line: Int, column: Int) in
                let location = converter.location(for: node.positionAfterSkippingLeadingTrivia)
                let offset = file.hasByteOrderMark && location.line == 1 ? ParsedFile.byteOrderMarkLength : 0
                return (location.line, location.column + offset)
            }
            let place = { (node: Syntax) -> String in
                let start = location(node)
                return joinKey(file.path, line: start.line, column: start.column)
            }
            for function in functions.found {
                let key = place(Syntax(function))
                facts[key] = TestFacts(function)
                identities[key] = SwiftTestingIdentity(function, location: location)
                declarations[key] = Syntax(function)
                traits[key] = ParameterCases.traits(of: function).map { trait in
                    let start = location(Syntax(trait))
                    let end = converter.location(for: trait.endPositionBeforeTrailingTrivia)
                    let offset = file.hasByteOrderMark && end.line == 1 ? ParsedFile.byteOrderMarkLength : 0
                    return SourceSpan(
                        start: SourcePosition(line: start.line, column: start.column),
                        end: SourcePosition(line: end.line, column: end.column + offset - 1)
                    )
                }
            }
            for initializer in functions.initializers {
                declarations[place(Syntax(initializer))] = Syntax(initializer)
            }
            suites[module, default: []].formUnion(functions.suites)
            properties[module, default: []] += functions.variables.flatMap { variable in
                TestProperty.properties(in: variable, path: file.path)
            }
            for alias in functions.aliases {
                if let named = CallReferenceBuilder.path(of: alias.initializer.value).last {
                    aliases[module, default: [:]][CallSignature.name(of: alias.name), default: []].insert(named)
                }
            }
        }
    }

    /// A test record for each test among `records`, from the test targets'
    /// parsed files; what each test writes, by test key; what each test
    /// helper writes, by helper key; and the test targets' properties.
    static func inventory(
        of records: [FunctionRecord],
        in parsed: [(module: String, file: ParsedFile)],
        testModules: Set<String>,
        generatedFiles: Set<String>
    ) -> Inventory {
        var found = Declarations()
        for (module, file) in parsed where testModules.contains(module) {
            found.add(file, module: module)
        }
        var references: [String: TestReferences] = [:]
        var testIdentities: [String: SwiftTestingIdentity] = [:]
        var traits: [String: [SourceSpan]] = [:]
        let tests = records.filter { $0.role == .test }.compactMap { record -> TestRecord? in
            let key = joinKey(record.file, line: record.range.start.line, column: record.range.start.column)
            guard let fact = found.facts[key] else {
                return nil
            }
            references[record.key] = fact.references
            testIdentities[record.key] = found.identities[key]
            if let spans = found.traits[key], spans.isEmpty == false {
                traits[record.key] = spans
            }
            return TestRecord(
                key: record.key,
                module: record.module,
                file: record.file,
                framework: fact.framework,
                kind: fact.kind,
                cases: fact.cases,
                assertions: fact.assertions,
                trials: fact.trials,
                generated: generatedFiles.contains(record.file)
            )
        }
        return Inventory(
            tests: tests,
            references: references,
            helperReferences: helperReferences(records: records, declarations: found.declarations),
            identities: testIdentities,
            traits: traits,
            suites: found.suites,
            aliases: found.aliases,
            properties: found.properties
        )
    }

    /// What each test helper among `records` writes, from its declaration
    /// among `declarations` (by `joinKey`), by helper key.
    private static func helperReferences(
        records: [FunctionRecord],
        declarations: [String: Syntax]
    ) -> [String: TestReferences] {
        var references: [String: TestReferences] = [:]
        for record in records where record.role == .helper && record.parentKey == nil && record.access != .local {
            let key = joinKey(record.file, line: record.range.start.line, column: record.range.start.column)
            guard let declaration = declarations[key] else {
                continue
            }
            let scan = TestBodyScan(viewMode: .sourceAccurate)
            if let function = declaration.as(FunctionDeclSyntax.self) {
                scan.walk(function.signature.parameterClause)
                function.body.map { scan.walk($0) }
            } else if let initializer = declaration.as(InitializerDeclSyntax.self) {
                scan.walk(initializer.signature.parameterClause)
                initializer.body.map { scan.walk($0) }
            }
            references[record.key] = scan.references
        }
        return references
    }

    /// Where a declaration starts.
    private static func joinKey(_ file: String, line: Int, column: Int) -> String {
        "\(file)|\(line)|\(column)"
    }
}
