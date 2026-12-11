//
//  SyntaxCouplingPBT+Trivia.swift
//  SwiftStatsCoreTests
//
//  The trivia relation of the syntax coupling (M7b, design §9.4, K15,
//  T11): a corpus file measured alone before and after trivia-only edits
//  (`TriviaEditGen`, the edits the reparse keeps) gives the same
//  per-function coupling, records matched by key, and the same types,
//  edges, cycles, module edges, unresolved extensions and module values,
//  positions left out: every `file`, `line` and `column` field, so a
//  type's declaration line, an edge's first-reference file and line and an
//  unresolved extension's place. The soak walks the same over every file
//  of SwiftStats' own `Sources/`, as P4.1's soak walks it.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingPBT {
    /// What the trivia relation compares of a measure: each record's key
    /// and coupling, sorted, and the block and module values with
    /// positions left out, each as JSON with sorted keys.
    struct TriviaView: Equatable {
        /// Each record's key and coupling JSON, sorted.
        let records: [String]
        /// The block's JSON, positions left out.
        let block: String
        /// The module values' JSON.
        let modules: String
    }

    /// The position fields the trivia relation leaves out, wherever they
    /// sit in the block's JSON.
    static let positionFields: Set<String> = ["file", "line", "column"]
    /// What the trivia tally counts when a kept edit lands in a file whose
    /// types have a stored edge.
    static let keptWithEdges = "an edit kept in a file with type edges"
    /// What it counts when a kept edit lands in a file with a computed
    /// fan-out.
    static let keptWithFanOut = "an edit kept in a file with a computed fan-out"

    /// `object` with every member named in `positionFields` removed, at
    /// any depth.
    static func withoutPositions(_ object: Any) -> Any {
        if let members = object as? [String: Any] {
            return members.filter { positionFields.contains($0.key) == false }.mapValues(withoutPositions)
        }
        if let elements = object as? [Any] {
            return elements.map(withoutPositions)
        }
        return object
    }

    /// `object` as it is: the hook of a measure with no planted defect.
    static func unadjusted(_ object: Any) -> Any {
        object
    }

    /// `value` as JSON with sorted keys, positions left out.
    static func canonical<Value: Encodable>(_ value: Value) -> String {
        canonical(value, adjust: unadjusted)
    }

    /// `value` as JSON with sorted keys, transformed by `adjust` and with
    /// positions left out.
    static func canonical<Value: Encodable>(_ value: Value, adjust: (Any) -> Any) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(value), let object = try? JSONSerialization.jsonObject(with: data),
              let canonical = try? JSONSerialization.data(
                withJSONObject: withoutPositions(adjust(object)),
                options: [.sortedKeys]
              ) else {
            return "unencodable"
        }
        return String(bytes: canonical, encoding: .utf8) ?? "not UTF-8"
    }

    /// The trivia view of `measured`.
    static func triviaView(_ measured: ScanMeasurements) -> TriviaView {
        triviaView(measured, adjust: unadjusted)
    }

    /// The trivia view of `measured`, its block's JSON transformed by
    /// `adjust` first (a planted defect's hook).
    static func triviaView(_ measured: ScanMeasurements, adjust: (Any) -> Any) -> TriviaView {
        TriviaView(
            records: measured.records.map { "\($0.key) \(canonical($0.coupling))" }.sorted(),
            block: canonical(measured.coupling.report, adjust: adjust),
            modules: canonical(measured.coupling.moduleValues)
        )
    }

    /// Whether `after`, the view of a file after trivia-only edits, is
    /// `before`. Records an issue per part that differs.
    static func checkTrivia(before: TriviaView, after: TriviaView) -> Bool {
        let gone = FunctionIdentityPBT.surplus(before.records, over: after.records)
        let new = FunctionIdentityPBT.surplus(after.records, over: before.records)
        return FunctionIdentityPBT.holds(
            [
                (
                    gone.isEmpty && new.isEmpty,
                    "changes records' coupling: [\(gone.joined(separator: "; "))] to [\(new.joined(separator: "; "))]"
                ),
                (before.block == after.block, "changes the block: \(before.block) to \(after.block)"),
                (before.modules == after.modules, "changes the module values: \(before.modules) to \(after.modules)")
            ],
            subject: "the syntax coupling under trivia-only edits"
        )
    }

    /// `bytes`, a file at `path`, measured alone.
    static func measuredFile(_ bytes: [UInt8], path: String) throws -> ScanMeasurements {
        let made = try CouplingPackage(single: bytes, path: path)
        defer { made.remove() }
        return PackageScanner.measure(
            made.targets,
            root: made.root,
            configuration: configuration,
            moduleNames: made.names,
            platformTable: table
        )
    }

    /// The trivia classes `trivia` falls in, by the edits kept and what
    /// the original file measured.
    static func triviaLabels(of trivia: TriviaCase, measured: ScanMeasurements) -> [String] {
        let kept = trivia.kept.isEmpty == false
        let edges = measured.coupling.report.typeEdges.isEmpty == false
        let fanOut = measured.records.contains { $0.coupling?.fanOut != nil }
        return TriviaEditGen.labels(of: trivia) + (kept && edges ? [keptWithEdges] : [])
            + (kept && fanOut ? [keptWithFanOut] : [])
    }

    /// Invariant: trivia-only edits of a corpus file (comments,
    /// whitespace, line breaks, CR LF, a byte order mark) leave every
    /// record's coupling, records matched by key, and the block's types,
    /// edges, cycles, module edges, unresolved extensions and module values
    /// unchanged, positions (`file`, `line`, `column`) left out.
    /// Why it holds: design §2 (every value is counted over tokens and
    /// node kinds; positions are recorded, never counted), K15.
    /// Why it might not: an edit the reparse refuses is no trivia edit
    /// and isn't made; positions do move, so they are left out of the
    /// comparison, as are the files the edges name (always this file).
    /// Oracle: metamorphic (the file before the edits); planted defects:
    /// an edge keyed by its first-reference line, a type path holding its
    /// declaration line (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "trivia-only edits of a corpus file change no coupling value, edge or cycle, positions left out",
        .timeLimit(PBTBudget.timeLimit)
    )
    func triviaLeavesCouplingAlone() async {
        let corpus = SourceCorpus.fixtures
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.triviaRuns), input: TriviaEditGen.cases(in: corpus)) { trivia in
            PBTTrace.note(trivia)
            let source = corpus[trivia.fileIndex]
            guard let before = try? Self.measuredFile(source.bytes, path: source.path),
                  let after = try? Self.measuredFile(trivia.edited, path: source.path) else {
                Issue.record("a corpus file or its edited bytes couldn't be written: \(trivia.path)")
                return
            }
            Self.triviaLabels(of: trivia, measured: before).forEach(tally.fire)
            if Self.checkTrivia(before: Self.triviaView(before), after: Self.triviaView(after)) == false {
                PBTTrace.firstFailure(trivia, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [Self.keptWithEdges, Self.keptWithFanOut, TriviaEditGen.keptLabels[.lineBreak] ?? ""],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }

    /// Invariant: `triviaLeavesCouplingAlone`'s, over every file of
    /// SwiftStats' own `Sources/`, each run a walk that edits every file
    /// with one drawn list of edits, each edit's kind moved along
    /// `TriviaEditGen.kinds` by the file's index.
    /// Why it holds: as `triviaLeavesCouplingAlone`.
    /// Why it might not: as that property; the corpus moves with the
    /// sources, so a seed replays only on the commit that printed it; the
    /// walk stops at its first failing file; it runs only in a long run,
    /// as often and as long as P4.1's soak (`FunctionIdentityPBT.soakWalks`
    /// and `soakMinutes`). Each file is measured alone, and no file of
    /// SwiftStats' sources, mostly one declaration each, stores a type
    /// edge alone (at scale 100 the edges antecedent fired for no file,
    /// the fan-out one 2,788 times): it is counted, not required; the
    /// corpus property covers edges.
    /// Oracle: metamorphic; planted defects: as that property's.
    /// Tier: Strict (stop-ship), soak only.
    @Test(
        "trivia-only edits of every file of SwiftStats' own sources change no coupling value, edge or cycle",
        .tags(.pbt, .soak),
        .enabled(if: PBTBudget.scale > 1),
        .timeLimit(.minutes(FunctionIdentityPBT.soakMinutes(scale: PBTBudget.scale)))
    )
    func ownSourcesKeepCoupling() async {
        let corpus = SourceCorpus.ownSources
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        let runs = PBTBudget.runs(FunctionIdentityPBT.soakRuns)
        let walks = FunctionIdentityPBT.soakWalks(runs: runs, files: corpus.count)
        await propertyCheck(count: walks, input: TriviaEditGen.edit.array(of: TriviaEditGen.editCount)) { edits in
            for (index, source) in corpus.enumerated() {
                let drawn = TriviaEditGen.rotated(edits, by: index)
                let trivia = TriviaCase(source: source, fileIndex: index, drawn: drawn)
                PBTTrace.note(trivia)
                guard let before = try? Self.measuredFile(source.bytes, path: source.path),
                      let after = try? Self.measuredFile(trivia.edited, path: source.path) else {
                    Issue.record("a source file or its edited bytes couldn't be written: \(trivia.path)")
                    return
                }
                Self.triviaLabels(of: trivia, measured: before).forEach(tally.fire)
                guard Self.checkTrivia(before: Self.triviaView(before), after: Self.triviaView(after)) else {
                    PBTTrace.firstFailure(trivia, latch: latch)
                    return
                }
            }
        }
        tally.report()
        tally.requireFired([Self.keptWithFanOut], unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
