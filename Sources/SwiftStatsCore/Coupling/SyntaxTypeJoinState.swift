//
//  SyntaxTypeJoinState.swift
//  SwiftStatsCore
//
//  The join's state, the extension join and the expected paths (M7b,
//  design §3.2, §3.3). SwiftCodeMetrics folds the extensions of a module
//  type into that type and gathers the others into one extension group
//  per extended type, resolved; SwiftStats keeps one record per extension.
//  So the join is by position: each fact, an unresolved extension's
//  included, joins the extension record of its file that starts at its
//  start, both counting attributes, else the innermost one holding its
//  start. A type nested in an extension has the path SwiftCodeMetrics
//  gives the type holding the outermost extension's fact, followed by the
//  record's components after the extension's rendered name.
//

import SwiftCodeMetrics

/// What the type join builds as it goes (`SyntaxTypeJoin`).
struct SyntaxTypeJoinState {
    /// The walk.
    let syntax: PackageSyntax
    /// The type records, placed.
    let placed: SyntaxTypeJoin.PlacedRecords
    /// The package's module names.
    let names: ModuleNames
    /// Every SwiftCodeMetrics type, in walk order.
    var entries: [SyntaxTypeJoin.Entry] = []
    /// Every extension fact.
    var facts: [SyntaxTypeJoin.Fact] = []
    /// The fact each extension record joined, by the record's place.
    var factOfRecord: [Int: Int] = [:]
    /// The warnings so far.
    var problems: [FunctionCouplingMapper.Problem] = []

    /// An empty state over `syntax` and `placed`.
    init(syntax: PackageSyntax, placed: SyntaxTypeJoin.PlacedRecords, names: ModuleNames) {
        self.syntax = syntax
        self.placed = placed
        self.names = names
    }

    /// `fact` of module `module`, held by the type at `holder`.
    private static func fact(_ fact: ExtensionFact, module: Int, holder: Int?) -> SyntaxTypeJoin.Fact {
        SyntaxTypeJoin.Fact(
            module: module,
            holder: holder,
            file: fact.file,
            range: fact.range.start ..< max(fact.range.start, fact.range.end),
            extendedType: fact.extendedType,
            record: nil
        )
    }

    /// Lists every type and fact, joins each fact to an extension
    /// record, and warns about facts and extension records that join
    /// nothing.
    mutating func joinExtensions() {
        for (moduleIndex, module) in syntax.modules.enumerated() {
            for (resultIndex, result) in module.analysis.types.enumerated() {
                var entry = SyntaxTypeJoin.Entry(
                    module: moduleIndex,
                    result: resultIndex,
                    isGroup: result.kind.rawValue == SyntaxTypeValues.Kind.extensionGroup.rawValue
                )
                for fact in result.extensions {
                    entry.facts.append(facts.count)
                    facts.append(Self.fact(fact, module: moduleIndex, holder: resultIndex))
                }
                entries.append(entry)
            }
            facts += module.analysis.unresolvedExtensions.map { Self.fact($0, module: moduleIndex, holder: nil) }
        }
        for index in facts.indices {
            joinFact(index)
        }
        for (index, record) in placed.types.enumerated()
        where record.kind == .extensionDeclaration && factOfRecord[index] == nil {
            let message = "extension of \(record.name) at \(record.file):\(record.range.start.line) "
                + "joins no SwiftCodeMetrics extension"
            problems.append(FunctionCouplingMapper.Problem(
                file: record.file,
                line: record.range.start.line,
                message: message
            ))
        }
    }

    /// The expected SwiftCodeMetrics path of the non-local record at
    /// `index`: its name, unless an extension record holds it, when
    /// the path of the type holding the outermost one's fact, followed
    /// by the record's components after that extension's name.
    func expectedPath(of index: Int) -> String {
        let record = placed.types[index]
        let enclosing = placed.extensions(in: record.file).filter { $0 != index && placed.contains($0, index) }
        let outermost = enclosing.min { lhs, rhs in
            guard let left = placed.ranges[lhs], let right = placed.ranges[rhs] else {
                return false
            }
            if left.lowerBound != right.lowerBound {
                return left.lowerBound < right.lowerBound
            }
            return left.upperBound > right.upperBound
        }
        guard let outermost, let factIndex = factOfRecord[outermost], let holder = facts[factIndex].holder else {
            return record.name
        }
        let prefix = placed.types[outermost].name + "."
        guard record.name.hasPrefix(prefix) else {
            return record.name
        }
        let path = syntax.modules[facts[factIndex].module].analysis.types[holder].key.path
        return (path + [String(record.name.dropFirst(prefix.count))]).joined(separator: ".")
    }

    /// Adds a warning on `file`, or on no file, at `line`, or line 0.
    mutating func problem(file: String?, line: Int?, message: String) {
        problems.append(FunctionCouplingMapper.Problem(file: file ?? "", line: line ?? 0, message: message))
    }

    /// Joins the fact at `index` to the extension record of its file
    /// starting at its start, else the innermost one holding its start,
    /// or warns that none does. A record keeps the first fact that
    /// joins it.
    private mutating func joinFact(_ index: Int) {
        let fact = facts[index]
        let candidates = placed.extensions(in: fact.file)
        let start = fact.range.lowerBound
        let exact = candidates.first { placed.ranges[$0]?.lowerBound == start }
        let holding = candidates.filter { placed.ranges[$0]?.contains(start) == true }
        guard let record = exact ?? SyntaxTypeJoin.innermost(holding, ranges: placed.ranges) else {
            let line = placed.offsets.line(of: start, in: fact.file) ?? 0
            let message = "SwiftCodeMetrics extension of \(fact.extendedType) at \(fact.file):\(line) "
                + "joins no extension record"
            problems.append(FunctionCouplingMapper.Problem(file: fact.file, line: line, message: message))
            return
        }
        facts[index].record = record
        if factOfRecord[record] == nil {
            factOfRecord[record] = index
        }
    }
}
