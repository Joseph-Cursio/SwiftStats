//
//  CrossCheckFactsGen+Reading.swift
//  SwiftStatsCoreTests
//
//  `CrossCheckFactsGen`'s facts with four decisions about the report they
//  are written into and read from (M7b, design §3.5, §5.4, §6.1, §6.5): the
//  options the index ran with, seven draws in ten holding an `edges:` rule;
//  what the function records say of the record each is nested in; the report's
//  schema; and the USRs the function records have, which say what function a
//  local type is in (`+ReadingLocals`). `drawn` always has this build's rule
//  alone, every `parentKey` chain whole, this build's schema and no local type
//  told apart by its function, and it doesn't change, so its census holds.
//
//  Three draws in ten have a schema from before M7 (§6.5: "before scan schema
//  9") and one in ten the first with it. A stored report from before M7 has
//  no index to read; the one drawn holds it all the same, so that only its
//  schema says the two sides aren't compared.
//
//  The records' chains are the three `drawn` has: a function nested in a
//  method, a local type's method and a second nested function, each
//  leading to a record in a type. A quarter of the draws leave out some of
//  the records the chains lead to, and a quarter close some chains into a
//  loop: a record nested in itself, or two records in no type nested in
//  each other. A scan gives neither, since it writes the record a function
//  is nested in, and nests no record in itself.
//
//  A run with no `edges:` rule has no type edges and no system modules in
//  its report (§5.4), so `expected` has none.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckFactsGen {
    /// The options the index ran with.
    enum RunOptions: String, CaseIterable, Sendable {
        /// This build's rule after the collector's other options.
        case amongOthers
        /// No option.
        case empty
        /// An option that speaks of the rule and isn't it.
        case mention
        /// The rule in its first version.
        case older
        /// Other options alone.
        case others
        /// This build's rule alone.
        case rule

        /// Two of the collector's other options.
        private static let otherOptions = ["units: v1", "types: v1"]

        /// The options, in order.
        var options: [String] {
            switch self {
            case .amongOthers:
                Self.otherOptions + CrossCheckSamples.ranIndex.options
            case .empty:
                []
            case .mention:
                ["references: v1, no edges: rule"]
            case .older:
                ["edges: v1"]
            case .others:
                Self.otherOptions
            case .rule:
                CrossCheckSamples.ranIndex.options
            }
        }

        /// Whether they hold an `edges:` rule, of any version (§5.4).
        var hasRule: Bool {
            switch self {
            case .amongOthers, .older, .rule:
                true
            case .empty, .mention, .others:
                false
            }
        }
    }

    /// What is done to the drawn function records' `parentKey` chains.
    enum ChainForm: String, CaseIterable, Sendable {
        /// The records the chains lead to are left out.
        case cut
        /// The nested record and the one it leads to, now in no type, are
        /// nested in each other.
        case mutualLoop
        /// The nested record is nested in itself.
        case ownLoop
        /// Nothing: every record is there.
        case whole
    }

    /// One draw of the facts with a report's decisions.
    struct ReadingDraw: Sendable, CustomTestStringConvertible {
        /// The facts drawn.
        let drawn: Drawn
        /// The options the index ran with.
        let options: RunOptions
        /// What is done to the chains.
        let form: ChainForm
        /// The report's schema.
        let schema: Int
        /// The USRs of the function records.
        let functions: ReadingFunctions
        /// The local types compared by their functions, by USR.
        let locals: [SpelledName: SyntaxTypeIdentity]
        /// The nested records it is done to; none when they stay whole.
        let nested: [String]
        /// The facts to write.
        let facts: CrossCheckFacts
        /// The facts the report holds: those written, with no type edge and
        /// no system module when the options hold no `edges:` rule.
        let expected: CrossCheckFacts

        /// The decisions, then the facts as drawn.
        var testDescription: String {
            let forms = ReadingFunctions.keys.map { "\($0): \(functions.forms[$0]?.rawValue ?? "-")" }
            return "schema \(schema), index options \(options.rawValue), chains \(form.rawValue) \(nested)\n"
                + "functions' USRs \(forms.joined(separator: ", "))\n" + drawn.testDescription
        }

        /// `drawn` in a report of `schema`, with the index run with
        /// `options`, `form` done to the chains `chains` picks, and the
        /// records' USRs as `functions` says.
        init(
            drawn: Drawn,
            options: RunOptions,
            form: ChainForm,
            chains: [Bool],
            schema: Int,
            functions: ReadingFunctions
        ) {
            self.drawn = drawn
            self.options = options
            self.form = form
            self.schema = schema
            self.functions = functions
            nested = form == .whole ? [] : zip(nestedRecords, chains).filter(\.1).map(\.0)
            var changed = drawn.facts
            changed.schemaVersion = schema
            changed.indexRun = CollectorStatus(
                name: CrossCheckSamples.ranIndex.name,
                state: .ran,
                version: CrossCheckSamples.ranIndex.version,
                reason: nil,
                options: options.options
            )
            for key in nested {
                Self.change(&changed.functionTypes, nested: key, form)
            }
            locals = nameFunctions(functions, in: &changed)
            facts = changed
            if options.hasRule == false {
                changed.typeEdges = []
                changed.systemModules = []
            }
            expected = changed
        }

        /// Does `form` to the chain of the record `key` in `functions`.
        private static func change(
            _ functions: inout [String: CrossCheckFacts.FunctionType],
            nested key: String,
            _ form: ChainForm
        ) {
            guard let record = functions[key], let parent = record.parentKey else {
                return
            }
            let nestedIn = { (outer: String) in
                CrossCheckFacts.FunctionType(module: record.module, typePath: nil, typeFile: nil, parentKey: outer)
            }
            switch form {
            case .cut:
                functions[parent] = nil
            case .mutualLoop:
                functions[parent] = nestedIn(key)
            case .ownLoop:
                functions[key] = nestedIn(key)
            case .whole:
                break
            }
        }
    }

    /// The drawn function records nested in another, one per chain.
    static let nestedRecords = [nestRecord, leafRecord, reedRecord]
    /// How many of ten draws ran with each options: seven hold a rule.
    static let runOptions: [RunOptions] = [
        .rule, .rule, .rule, .amongOthers, .amongOthers, .older, .older, .empty, .mention, .others
    ]
    /// The forms of the chains: whole in half the draws, cut in a quarter
    /// and closed in a quarter.
    static let chainForms: [ChainForm] = [.whole, .whole, .whole, .whole, .cut, .cut, .mutualLoop, .ownLoop]
    /// Which chains the form is done to: each pick of one or more.
    static let chainPicks: [[Bool]] = {
        let either = [false, true]
        let picks = either.flatMap { first in
            either.flatMap { second in either.map { [first, second, $0] } }
        }
        return picks.filter { $0.contains(true) }
    }()
    /// The first schema of a scan with M7's results (design §6.5).
    static let firstWithIndex = 9
    /// How many of ten draws have this build's schema.
    private static let currentSchemas = 6
    /// The schemas ten draws have: this build's, one the first with M7's
    /// results, and three from before it.
    static let schemas = Array(repeating: ScanReport.currentSchemaVersion, count: currentSchemas)
        + [firstWithIndex, firstWithIndex - 1, firstWithIndex - 1, 1]
    /// The facts, with a report's decisions.
    static let withReading = zip(
        drawn,
        Pick.element(of: runOptions),
        Pick.element(of: chainForms),
        Pick.element(of: chainPicks),
        Pick.element(of: schemas),
        functionForms
    )
    .map { drawn, options, form, chains, schema, functions in
        ReadingDraw(
            drawn: drawn,
            options: options,
            form: form,
            chains: chains,
            schema: schema,
            functions: functions
        )
    }

    /// The label of type edges drawn beside a run with no `edges:` rule.
    static let rulelessRows = "index rows with no `edges:` option"
    /// The label of a record whose `parentKey` no record has.
    static let cutChain = "a `parentKey` chain cut short"
    /// The label of records whose `parentKey`s never end.
    static let chainLoop = "a `parentKey` loop"
    /// The label of a report whose schema is from before M7.
    static let earlySchema = "a schema from before M7"
    /// The label of a syntax edge whose references inside an `#if` were
    /// counted, and are some.
    static let countedConditional = "a syntax edge with references inside an `#if`"
    /// The label of one whose references inside an `#if` weren't counted.
    static let uncountedConditional = "a syntax edge whose references inside an `#if` weren't counted"
    /// What 200 runs must reach (design D14 with a margin of a half: 101 of
    /// 1,000 draws).
    static let readingLabels = [
        rulelessRows, cutChain, chainLoop, earlySchema, countedConditional, uncountedConditional
    ] + readingLocalLabels

    /// What `draw` reaches: each of its four decisions, and what the drawn
    /// edges and rows hold that a report may leave null.
    static func labels(of draw: ReadingDraw) -> Set<String> {
        var labels: Set = [
            "index options \(draw.options.rawValue)", "chains \(draw.form.rawValue)", "schema \(draw.schema)"
        ]
        if draw.schema < firstWithIndex {
            labels.insert(earlySchema)
        }
        if draw.options.hasRule == false, draw.facts.typeEdges.isEmpty == false {
            labels.insert(rulelessRows)
        }
        switch draw.form {
        case .cut:
            labels.insert(cutChain)
        case .mutualLoop, .ownLoop:
            labels.insert(chainLoop)
        case .whole:
            break
        }
        for edge in draw.facts.syntaxEdges {
            switch edge.conditionalReferences {
            case nil:
                labels.insert(uncountedConditional)
            case let count? where count > 0:
                labels.insert(countedConditional)
            default:
                break
            }
        }
        if draw.expected.typeEdges.contains(where: { row in
            [row.target, row.source].contains { $0?.localTo.isEmpty == false }
        }) {
            labels.insert(apartEnd)
        }
        return labels.union(localLabels(draw.functions, draw.locals, in: draw.facts))
    }
}
