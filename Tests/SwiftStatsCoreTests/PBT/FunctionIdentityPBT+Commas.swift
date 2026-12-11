//
//  FunctionIdentityPBT+Commas.swift
//  SwiftStatsCoreTests
//
//  P4.4: adding or removing a trailing comma before `)`, `]` or `>` in a
//  real file changes no record's key, kind, parent link or body hash, nor
//  the record count. Its check, its classes, the property, its examples
//  (commas added in a parameter clause and a generic parameter clause,
//  and removed from an array literal in a body), and a meta-test that
//  feeds planted defects' records to the check.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.4: a trailing comma added or removed.
extension FunctionIdentityPBT {
    /// What P4.4's tally counts when some record's range holds the comma,
    /// the antecedent P4.4 needs: it fires in 821 of `StructuralGenTests`'s
    /// 1,000 cases (design D14: `(1 - 0.821)^100`, about 2 * 10^-75, is
    /// the chance a run of 100 misses it).
    static let commaInRecord = "a comma a record's range holds"

    /// A generic function without trailing commas, and one whose body's
    /// array literal ends in one.
    static let commaSource = """
        func scale<Element>(_ values: [Element], by factor: Int) -> [Element] {
            values.flatMap { Array(repeating: $0, count: factor) }
        }
        func pair() -> [Int] {
            [1, 2,]
        }

        """

    /// Whether `after`, the records of `comma`'s file with its comma added
    /// or removed, are `before`, its records, record for record, with the
    /// same keys, kinds, parent links and body hashes. Records an issue
    /// for each law that fails.
    static func checkComma(_ comma: CommaCase, before: [FunctionRecord], after: [FunctionRecord]) -> Bool {
        var laws = [(before.count == after.count, "gives \(after.count) records, not \(before.count)")]
        for (old, new) in zip(before, after) {
            laws.append((identity(old) == identity(new), "changes \(identity(old)) to \(identity(new))"))
        }
        return holds(laws, subject: "collecting \(comma.testDescription)")
    }

    /// The classes `comma`, whose file has `records`, falls in, for P4.4's
    /// tally: the generator's, and whether some record's range holds it.
    static func commaLabels(of comma: CommaCase, records: [FunctionRecord]) -> [String] {
        let held = records.contains { $0.range.contains(comma.site.position) }
        return (CommaEditGen.labels(of: comma) + (held ? [commaInRecord] : [])).sorted()
    }

    /// The case editing the comma place of `commaSource` that is the
    /// `index`th of its places with change `change` and closer `closer`.
    static func commaCase(
        _ change: CommaSite.Change,
        before closer: String,
        index: Int
    ) throws -> (CommaCase, CorpusSource) {
        let file = try corpusSource(Self.commaSource)
        let sites = CommaEditGen.sites(in: file)
        let matching = sites.indices.filter { sites[$0].change == change && sites[$0].closer == closer }
        let pick = try #require(matching.dropFirst(index).first)
        return (try #require(CommaCase(source: file, fileIndex: 0, pick: pick)), file)
    }

    /// The records of `source` and of `comma`'s edited bytes, collected as
    /// P4.4's body collects them.
    static func commaRecords(
        _ comma: CommaCase,
        of source: CorpusSource
    ) throws -> (before: [FunctionRecord], after: [FunctionRecord]) {
        let original = try #require(ParsedFileHarness.decoded(source.data))
        let edited = try #require(ParsedFileHarness.decoded(Data(comma.edited)))
        return (
            FunctionCollector.collect(original.tree, context: context(of: original)),
            FunctionCollector.collect(edited.tree, context: context(of: edited))
        )
    }

    // MARK: P4.4

    /// Invariant: adding a trailing comma before a `)`, `]` or `>` of a
    /// fixture file, or removing one there, changes no record's key, kind,
    /// parent link or body hash, nor the record count.
    /// Why it holds: since SE-0439 a comma before `)`, `>` or `]` is a
    /// formatting choice, not code (`CanonicalText`'s doc comment): keys
    /// and body hashes are rendered without it (PRD §6.1, §6.6).
    /// Why it might not: a comma that changes the parse, such as one
    /// ending an array type in a signature, is no trailing comma, and the
    /// reparse refuses it; one after a parenthesised expression keeps the
    /// node kinds, so it is kept and the law covers it.
    /// Oracle: metamorphic (the file before the edit); planted defects:
    /// the body hash and keys keeping trailing commas (detected in
    /// calibration), the body hash of the comma's holders moving
    /// (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "adding or removing a trailing comma before ), ] or > changes no record's key, kind, parent or body hash",
        .timeLimit(PBTBudget.timeLimit)
    )
    func trailingCommaKeepsIdentity() async {
        let corpus = SourceCorpus.fixtures
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.corpusRuns), input: CommaEditGen.cases(in: corpus)) { comma in
            PBTTrace.note(comma)
            let source = corpus[comma.fileIndex]
            guard let original = ParsedFileHarness.decoded(source.data, path: source.path),
                  let edited = ParsedFileHarness.decoded(Data(comma.edited), path: source.path) else {
                Issue.record("a corpus file or its edited bytes didn't decode as UTF-8: \(comma.path)")
                return
            }
            let before = FunctionCollector.collect(original.tree, context: Self.context(of: original))
            let after = FunctionCollector.collect(edited.tree, context: Self.context(of: edited))
            Self.commaLabels(of: comma, records: before).forEach(tally.fire)
            if Self.checkComma(comma, before: before, after: after) == false {
                PBTTrace.firstFailure(comma, latch: latch)
            }
        }
        tally.report()
        tally.requireFired([Self.commaInRecord], unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a trailing comma added to a parameter clause or a generic parameter clause changes no key")
    func signatureCommaKeepsKey() throws {
        for closer in [")", ">"] {
            let (comma, source) = try Self.commaCase(.addition, before: closer, index: 0)
            let (before, after) = try Self.commaRecords(comma, of: source)

            #expect(Self.checkComma(comma, before: before, after: after))
            #expect(comma.site.isInBody == false)
            #expect(before.first?.key == "Lib::func scale<Element>(_: [Element], by: Int) -> [Element]")
        }
    }

    @Test("a trailing comma removed from an array literal in a body keeps the body hash")
    func bodyCommaKeepsHash() throws {
        let (comma, source) = try Self.commaCase(.removal, before: "]", index: 0)
        let (before, after) = try Self.commaRecords(comma, of: source)

        #expect(Self.checkComma(comma, before: before, after: after))
        #expect(comma.site.isInBody)
        #expect(comma.site.position == SourcePosition(line: 5, column: 10))
        #expect(comma.edited.count == source.bytes.count - 1)
    }

    @Test("a planted defect's records fail P4.4's law")
    func commaDefectsDetected() throws {
        let (comma, source) = try Self.commaCase(.removal, before: "]", index: 0)
        let (before, after) = try Self.commaRecords(comma, of: source)
        let moved = after.map { record in
            record.range.contains(comma.site.position) ? record.bodyHash + "," : record.bodyHash
        }

        #expect(Self.checkComma(comma, before: before, after: after))
        PlantedDefect.expectDetected("the body hash of the comma's holders moving", sourceLocation: #_sourceLocation) {
            Self.checkComma(comma, before: before, after: Self.replacingHashes(of: after, with: moved))
        }
    }
}
