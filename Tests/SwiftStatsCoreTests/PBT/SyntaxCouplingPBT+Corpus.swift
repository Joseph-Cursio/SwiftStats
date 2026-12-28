//
//  SyntaxCouplingPBT+Corpus.swift
//  SwiftStatsCoreTests
//
//  The per-function laws walked over every file of the fixture corpus
//  (M7b, design §9.4; a finite domain, so `@Test(arguments:)`, not
//  sampled): each file measured alone, as the one file of a target, as a
//  scan measures it. SwiftCodeMetrics' parameter count, with a placed
//  record's taken from its first accessor (§2.2), equals SwiftStats' own
//  for every record that has both; and each computed record's receiver
//  counts sum to its fan-out, its distinct base names no more than its
//  headline (SwiftCodeMetrics Spec §8.1).
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingPBT {
    /// One record's two parameter counts.
    struct ParameterPair {
        /// The record's key.
        let key: String
        /// SwiftCodeMetrics' count, placement mapped.
        let library: Int?
        /// SwiftStats' own count.
        let own: Int?
    }

    /// The corpus files' paths, the arguments of the corpus walks.
    static let corpusPaths = SourceCorpus.fixtures.map(\.path)

    /// The file at `path` measured alone, with the package it was written
    /// to, removed once measured.
    static func measuredAlone(_ path: String) throws -> (measured: ScanMeasurements, inputs: SyntaxWalkHarness.Inputs) {
        let source = try #require(SourceCorpus.fixtures.first { $0.path == path })
        return try measuredAlone(source.bytes, path: path)
    }

    /// `bytes`, a file at `path`, measured alone, with the package it was
    /// written to, removed once measured.
    static func measuredAlone(
        _ bytes: [UInt8],
        path: String
    ) throws -> (measured: ScanMeasurements, inputs: SyntaxWalkHarness.Inputs) {
        let made = try CouplingPackage(single: bytes, path: path)
        defer { made.remove() }
        let measured = PackageScanner.measure(
            made.targets,
            root: made.root,
            configuration: configuration,
            moduleNames: made.names,
            platformTable: table
        )
        let inputs = SyntaxWalkHarness.Inputs(
            root: made.root,
            targets: made.targets,
            parsedByTarget: [measured.parsed.map(\.file)],
            names: made.names
        )
        return (measured, inputs)
    }

    /// Each record of `measured` that SwiftCodeMetrics gave parameter
    /// kinds, with SwiftCodeMetrics' count from `inputs`' walk (a placed
    /// record's from its first accessor's function, §2.2) and its own.
    static func parameterPairs(_ measured: ScanMeasurements, inputs: SyntaxWalkHarness.Inputs) -> [ParameterPair] {
        let syntax = inputs.walk(.serial, table: table)
        let joined = SyntaxRecordJoin.join(measured.records, syntax: syntax, files: measured.parsed)
        let library = { (index: Int) -> Int? in
            joined.matches[index].flatMap { match in
                syntax.modules[match.module].analysis.functions[match.record].parameters?.parameterCount
            }
        }
        return joined.records.enumerated().compactMap { index, record in
            guard record.coupling?.parameters != nil else {
                return nil
            }
            var count = library(index)
            if record.coupling?.status == .placed {
                let accessors = joined.records.indices.filter { place in
                    joined.records[place].kind == .accessor && joined.records[place].parentKey == record.key
                }
                count = accessors.lazy.compactMap(library).first
            }
            return ParameterPair(key: record.key, library: count, own: record.parameterCount)
        }
    }

    /// Whether every pair's two counts agree. Records an issue naming
    /// each pair that doesn't.
    static func checkParameterCounts(_ pairs: [ParameterPair]) -> Bool {
        let differing = pairs.filter { $0.library != $0.own }.map { pair in
            "\(pair.key): \(pair.library.map(String.init) ?? "none") against \(pair.own.map(String.init) ?? "none")"
        }
        return FunctionIdentityPBT.holds(
            [
                (
                    differing.isEmpty,
                    "gives parameter counts apart from SwiftStats' own: \(differing.joined(separator: "; "))"
                )
            ],
            subject: "SwiftCodeMetrics' parameter counts"
        )
    }

    /// Whether every fan-out's receiver counts sum to its headline, its
    /// implicit member and its chained calls, and its distinct base names
    /// are no more than its headline. Records an issue per law naming the
    /// records that break it.
    static func checkReceivers(_ fanOuts: [(key: String, fanOut: FunctionCoupling.FanOut)]) -> Bool {
        let unsummed = fanOuts.filter { entry in
            entry.fanOut.byReceiver.total != entry.fanOut.headline + entry.fanOut.implicitMember + entry.fanOut.chained
        }
        let surplus = fanOuts.filter { $0.fanOut.distinctBaseNames > $0.fanOut.headline }
        return FunctionIdentityPBT.holds(
            [
                (
                    unsummed.isEmpty,
                    "gives receiver counts apart from their fan-out: " + unsummed
                        .map { entry in
                            let fanOut = entry.fanOut
                            return "\(entry.key) \(fanOut.byReceiver.total) against \(fanOut.headline) + "
                                + "\(fanOut.implicitMember) + \(fanOut.chained)"
                        }
                        .joined(separator: "; ")
                ),
                (
                    surplus.isEmpty,
                    "gives more distinct base names than calls: " + surplus
                        .map { "\($0.key) \($0.fanOut.distinctBaseNames) over \($0.fanOut.headline)" }
                        .joined(separator: "; ")
                )
            ],
            subject: "the function coupling's fan-out"
        )
    }

    /// The fan-outs of `records`, keyed.
    static func fanOuts(_ records: [FunctionRecord]) -> [(key: String, fanOut: FunctionCoupling.FanOut)] {
        records.compactMap { record in record.coupling?.fanOut.map { (record.key, $0) } }
    }

    /// Invariant: for every record of a corpus file that SwiftCodeMetrics
    /// gave parameter kinds, its parameter count (a placed record's from
    /// its first accessor) equals SwiftStats' own.
    /// Why it holds: design §2.2 (both count a function's declared
    /// parameters; a subscript's or property's are its accessor's, where
    /// SwiftCodeMetrics measures them).
    /// Why it might not: the two are independent implementations over
    /// one tree; a placement mapped to the wrong accessor, or a record
    /// joined to the wrong function, would move one count only; every file
    /// of the corpus is walked, alone (cross-file names don't touch the
    /// count).
    /// Oracle: reference (SwiftStats' own counter, an independent
    /// implementation); planted defect: a count off by one (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "every corpus record's SwiftCodeMetrics parameter count, placement mapped, equals SwiftStats' own",
        .timeLimit(PBTBudget.timeLimit),
        arguments: corpusPaths
    )
    func parameterCountsAgree(path: String) throws {
        let (measured, inputs) = try Self.measuredAlone(path)
        let pairs = Self.parameterPairs(measured, inputs: inputs)

        #expect(Self.checkParameterCounts(pairs), "\(path)")
    }

    /// Invariant: for every computed record of a corpus file, its receiver
    /// counts sum to its headline fan-out, implicit member calls and
    /// chained calls, and its distinct base names are no more than its
    /// headline.
    /// Why it holds: SwiftCodeMetrics Spec §8.1 (every call key has one
    /// receiver kind; distinct base names are taken over the headline's
    /// calls) and the mapper names each receiver kind once (§2.2).
    /// Why it might not: a receiver kind the mapper didn't name, or named
    /// twice, moves the sum; every file of the corpus is walked.
    /// Oracle: postconditions; planted defects: chained calls dropped from
    /// the receivers, a base name counted per call (meta-test). A sum can't
    /// show two receiver columns swapped:
    /// `FunctionCouplingMapperPBT.rawValuesMapByTheTable` does.
    /// Tier: Strict (stop-ship).
    @Test(
        "every corpus record's receiver counts sum to its fan-out, its distinct base names no more than its headline",
        .timeLimit(PBTBudget.timeLimit),
        arguments: corpusPaths
    )
    func receiversSumToFanOut(path: String) throws {
        let (measured, _) = try Self.measuredAlone(path)

        #expect(Self.checkReceivers(Self.fanOuts(measured.records)), "\(path)")
    }
}
