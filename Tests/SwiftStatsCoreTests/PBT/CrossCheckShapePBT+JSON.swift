//
//  CrossCheckShapePBT+JSON.swift
//  SwiftStatsCoreTests
//
//  The JSON of the cross-check's block (M7b, design §6.6): a block reads
//  back equal from it and is written again byte for byte, whether its sides
//  were compared or not; it has exactly the design's fields, a missing value
//  as null (`CrossCheckShapePBT+JSONKeys`), each holding what its name says
//  (`CrossCheckShapePBT+JSONValues`); and each name of a family, a kind and
//  a reason reads back, where a name none has is refused.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckShapePBT {
    /// A block's JSON, and what reading it gives.
    struct BlockCopies {
        /// The block as written.
        let written: Data
        /// The block read back from it.
        let readBack: CrossCheckReport
        /// That block, written again.
        let rewritten: Data

        /// What `written` gives, written again by `encode`.
        init(reading written: Data, encode: (CrossCheckReport) throws -> Data) throws {
            self.written = written
            readBack = try JSONDecoder().decode(CrossCheckReport.self, from: written)
            rewritten = try encode(readBack)
        }
    }

    /// The types whose names the block's JSON spells by hand.
    enum NamedType: CaseIterable, Sendable {
        /// `CrossCheckFamily`.
        case family
        /// `CrossCheckKind`.
        case kind
        /// `CrossCheckNotCompared.Reason`.
        case reason

        /// Every name the design gives it: §6.6's families, §6.3's kinds and
        /// §6.5's reasons.
        var names: [String] {
            switch self {
            case .family:
                CrossCheckShape.familyList

            case .kind:
                CrossCheckShape.kindList

            case .reason:
                ["predatesM7", "needsIndex", "noIndexRows", "indexPredatesM7b"]
            }
        }

        /// Three names it hasn't: one of its own in another case, a name of
        /// another of the three types, and none at all.
        var unknown: [String] {
            switch self {
            case .family:
                ["ModulePairs", "unclassified", ""]

            case .kind:
                ["CrossModule", "modulePairs", ""]

            case .reason:
                ["NeedsIndex", "noIndexValue", ""]
            }
        }

        /// The name of the value read from `written`, a list of one name, and
        /// that value written again.
        func recoded(_ written: Data) throws -> (name: String?, written: Data) {
            switch self {
            case .family:
                try recoded(written, as: CrossCheckFamily.self)

            case .kind:
                try recoded(written, as: CrossCheckKind.self)

            case .reason:
                try recoded(written, as: CrossCheckNotCompared.Reason.self)
            }
        }

        /// `recoded(_:)` as `Value`.
        private func recoded<Value: Codable & RawRepresentable>(
            _ written: Data,
            as _: Value.Type
        ) throws -> (name: String?, written: Data) where Value.RawValue == String {
            let values = try JSONDecoder().decode([Value].self, from: written)
            return (values.first?.rawValue, try JSONEncoder().encode(values))
        }
    }

    /// One name, and whether its type has it.
    struct SpelledName: Sendable, CustomTestStringConvertible {
        /// The type.
        let type: NamedType
        /// The name.
        let name: String
        /// Whether the design gives the type that name.
        let isKnown: Bool

        /// The type, the name and whether it is one of the type's.
        var testDescription: String {
            "\(type) \"\(name)\", \(isKnown ? "known" : "unknown")"
        }
    }

    /// The JSON's base runs: the rarest required antecedent, a test module's
    /// item, comes in 166 of `CrossCheckFactsGenTests`' 1,000 draws with an
    /// index run, so 200 runs miss it with chance `(1 - 0.166)^200`, about
    /// 2 × 10⁻¹⁶ (design D14's 10⁻⁶, which asks for 77); a block not
    /// compared comes in 239, and the rest in 334 or more. A container's
    /// referrer, which has fields of its own, comes in 96, short of the 101
    /// that a margin of a half asks for, so it isn't required; and no draw
    /// lacks a target class, and few have an instability of more than two
    /// decimals (17 a syntax side's, none an index side's). `fixtureJSON`,
    /// `missingValuesJSON` and `exactNumbersJSON` have them.
    static let jsonRuns = 200
    /// The antecedents the JSON must reach: a block that isn't compared, and
    /// an item of each family and side.
    static let jsonAntecedents = CrossCheckFactsGen.runLabels
    /// Every name of the three types, and three that each hasn't.
    static let spelledNames = NamedType.allCases.flatMap { type in
        type.names.map { SpelledName(type: type, name: $0, isKnown: true) }
            + type.unknown.map { SpelledName(type: type, name: $0, isKnown: false) }
    }

    /// The first line of `first` that isn't the same line of `second`.
    private static func firstDifference(_ first: Data, _ second: Data) -> String {
        let lines = [first, second].map { $0.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false) }
        let pair = zip(lines[0], lines[1]).first { $0 != $1 }
        let text = { (line: Data) in String(bytes: line, encoding: .utf8) ?? "not UTF-8" }
        return pair.map { "\(text($0)), then \(text($1))" } ?? "\(lines[0].count) lines, then \(lines[1].count)"
    }

    /// What is wrong with `copies`, the JSON of `block`, made from `facts`:
    /// that it doesn't read, or reads as another block, or is written again
    /// otherwise, or hasn't §6.6's fields, or has one that holds another's
    /// value, or that its counts or fixed lists are others.
    static func jsonFailures(
        _ copies: Result<BlockCopies, any Error>,
        of block: CrossCheckReport,
        _ facts: CrossCheckReference.Facts
    ) -> [String] {
        switch copies {
        case .failure(let error):
            return [PBTTrace.ascii("the block doesn't read back: \(error)")]

        case .success(let json):
            guard let written = (try? JSONSerialization.jsonObject(with: json.written)) as? [String: Any] else {
                return ["the block isn't written as an object"]
            }
            var failures: [String] = []
            // `==` takes two spellings of one text as equal; the scalars don't.
            let spelled = [block, json.readBack].map { Array("\($0)".unicodeScalars) }
            if json.readBack != block || spelled[0] != spelled[1] {
                failures.append("the block reads back as another")
            }
            if json.rewritten != json.written {
                failures.append("written again otherwise: \(firstDifference(json.written, json.rewritten))")
            }
            failures += keyFailures(written, facts) + valueFailures(written, of: block)
            return (failures + derivedFailures(written, of: block)).map(PBTTrace.ascii)
        }
    }

    /// What is wrong with reading `spelled` and writing it again.
    static func nameFailures(_ spelled: SpelledName) throws -> [String] {
        let written = try JSONEncoder().encode([spelled.name])
        do {
            let (name, rewritten) = try spelled.type.recoded(written)
            guard spelled.isKnown else {
                return ["\(spelled.testDescription) reads as \(name ?? "nothing")"]
            }
            return name == spelled.name && rewritten == written
                ? [] : ["\(spelled.testDescription) reads as \(name ?? "nothing") and is written again otherwise"]
        } catch is DecodingError {
            return spelled.isKnown ? ["\(spelled.testDescription) doesn't read"] : []
        }
    }

    /// Invariant: a block's JSON reads back as the block, and that is
    /// written again as the same bytes; the block, its parts and each item
    /// and endpoint have exactly §6.6's fields, each with the value its name
    /// stands for, a missing one as null; and the counts and fixed lists,
    /// which aren't read back, are those of its items and of the design.
    /// Why it holds: each type's fields are written by name, every one
    /// whatever its value, but for `localTo`, `sharedBy` and a referrer's
    /// other end; and an item's family and side say what else to read.
    /// Why it might not: a synthesized encoder leaves a missing value out,
    /// and a decoder that reads it back as nil hides that from a round trip;
    /// a name written one way and read another; two names exchanged by the
    /// writer and the reader alike; and a value written twice alike, but
    /// wrong, where nothing reads it.
    /// Oracle: round trip, and reference (`CrossCheckShape`'s field sets and
    /// `valueFailures`' table of names, from §6.6's table); shares
    /// Foundation's coders, the adapter of the facts and the block's own
    /// values, which other properties check; planted defects:
    /// `omittedNullDetected`, `exchangedFieldsDetected`. A block that isn't
    /// compared, and what holds only there, is on facts no scan gives
    /// (`CrossCheckFactsGen.withRun`).
    /// Tier: Strict (stop-ship).
    @Test(
        "the block reads back from its JSON and is written again alike, with exactly each item's fields and values",
        .timeLimit(PBTBudget.timeLimit)
    )
    func crossCheckJSONRoundTrips() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.jsonRuns), input: CrossCheckFactsGen.withRun) { draw in
            PBTTrace.note(draw)
            for label in CrossCheckFactsGen.labels(of: draw) {
                tally.fire(label)
            }
            let block = CrossCheck.make(draw.facts)
            let copies = Result {
                try BlockCopies(reading: try ScanReportEncoder.encode(block)) { try ScanReportEncoder.encode($0) }
            }
            let failures = Self.jsonFailures(copies, of: block, CrossCheckFactsGen.reference(draw.facts))
            if Self.checkEmpty(failures) == false {
                PBTTrace.firstFailure(draw, latch: latch, clauses: failures)
            }
        }
        tally.report()
        tally.requireFired(Self.jsonAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    /// Invariant: each name the design gives a family, a kind or a reason
    /// reads as the value of that name and is written again by it, and any
    /// other name is refused.
    /// Why it holds: the three read and write their raw values by hand, and
    /// refuse one that gives no value.
    /// Why it might not: a raw value may be spelled unlike the design, and a
    /// name that doesn't read could be taken as some value.
    /// Oracle: round trip over the design's lists (§6.3, §6.5, §6.6); shares
    /// Foundation's coders.
    /// Tier: Strict (stop-ship).
    @Test(
        "each name of a family, kind or reason reads back, and a name none has is refused",
        .timeLimit(PBTBudget.timeLimit),
        arguments: spelledNames
    )
    func codingRejectsUnknownValues(_ spelled: SpelledName) throws {
        #expect(Self.checkEmpty(try Self.nameFailures(spelled)))
    }
}
