//
//  ReportCompressionPBT+Totality.swift
//  SwiftStatsCoreTests
//
//  P12.1's totality half: any bytes inflate or throw a corrupt report, at
//  any length, and what inflates has exactly the length asked for. Its
//  examples, each calling the shared check: a stored report with junk
//  after it, which reads back since the decoder stops at the final block;
//  bytes that aren't DEFLATE and a stream cut short, which throw a corrupt
//  report; and the meta-test feeding planted defects' output to the
//  check.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P12.1's totality property, its examples and planted defects.
extension ReportCompressionPBT {
    /// The totality property's base runs, over the engine's 100: a run
    /// deflates a report of at most 512 bytes and inflates once, tens of
    /// microseconds, and more runs damage more streams in more places. Its
    /// outcomes are required: a read that returns, which an intact stream
    /// or one with junk after it, read at its report's length, always
    /// gives (142 of `CompressionGenTests`' 1,000 draws; design D14:
    /// `(1 - 0.142)^300`, about 10^-20, is the chance a run misses it), and
    /// one that throws, which most draws give. So is such a stream of a
    /// non-empty report read at length 0, the rarest (62 of 1,000:
    /// `(1 - 0.062)^300`, about 5 * 10^-9).
    static let readRuns = 300
    /// What the totality property's tally counts when `inflate` returns.
    static let returned = "inflate returned"
    /// What it counts when `inflate` throws.
    static let threw = "inflate threw"
    /// What the totality property must reach: both outcomes, and a stream
    /// that reads back read at length 0.
    static let readRequired = [returned, threw, readsBackAtZero]
    /// What the meta-test counts for bytes drawn at random.
    static let randomBytes = "bytes drawn at random"
    /// What it counts for an intact stream.
    static let intactStream = "an intact stream"
    /// What it counts for a stream with junk after it.
    static let junkStream = "a stream with junk after it"
    /// What it counts for a stream cut short.
    static let truncatedStream = "a stream cut short"
    /// What it counts for a stream with a bit flipped.
    static let flippedStream = "a stream with a bit flipped"
    /// What it counts for a length the source's own.
    static let ownLength = "read at the source's own length"
    /// What it counts for an intact stream, or one with junk after it,
    /// read at its report's length: an input that always reads back.
    static let readsBack = "an intact or junk-followed stream at its own length"
    /// What it counts for a negative length.
    static let negativeLength = "a negative length"
    /// What it counts for `Int.max` or `Int.min`.
    static let extremeLength = "Int.max or Int.min"
    /// What it counts, and the totality property requires, for an intact
    /// stream of a non-empty report, or one with junk after it, read at
    /// length 0: an input that inflates to more than 0 bytes, so a length
    /// check that let 0 through ("length unknown") returns too many.
    static let readsBackAtZero = "an intact or junk-followed stream of a report read at 0"

    /// Whether `input` reads a non-empty report's stream at length 0.
    static func readsAtZero(_ input: CompressionReadCase) -> Bool {
        input.lengthRead == 0 && input.ownLength > 0
    }

    /// The classes `input` falls in.
    static func readLabels(of input: CompressionReadCase) -> [String] {
        let isOwn = input.lengthRead == input.ownLength
        var labels = [(isOwn, ownLength), (input.lengthRead < 0, negativeLength)]
        labels.append(([Int.max, Int.min].contains(input.lengthRead), extremeLength))
        switch input.source {
        case .bytes:
            labels.append((true, randomBytes))
        case let .stream(_, _, damage):
            switch damage {
            case .flip:
                labels.append((true, flippedStream))
            case .intact:
                labels += [(true, intactStream), (isOwn, readsBack), (readsAtZero(input), readsBackAtZero)]
            case .junk:
                labels += [(true, junkStream), (isOwn, readsBack), (readsAtZero(input), readsBackAtZero)]
            case .truncated:
                labels.append((true, truncatedStream))
            }
        }
        return labels.filter(\.0).map(\.1)
    }

    /// Whether `deflated` and `read`, what `ReportCompression` gives for
    /// `input`'s report and bytes, hold the totality law: deflating
    /// doesn't throw, and inflating returns exactly the length asked for
    /// or throws `StoreError.corruptReport`. Records an issue for each law
    /// that fails.
    static func checkRead(_ input: CompressionReadCase, deflated: Coded, read: Coded) -> Bool {
        let count = (try? read.get())?.count
        return holds(
            [
                ((try? deflated.get()) != nil, "throws deflating its report"),
                (count == nil || count == input.lengthRead, "returns \(count ?? 0) bytes"),
                (count != nil || isCorruptReport(read), "throws other than a corrupt report")
            ],
            subject: input.testDescription
        )
    }

    // MARK: P12.1, totality

    /// Invariant: any bytes inflate or throw `StoreError.corruptReport` at
    /// any length, and what inflates has exactly the length asked for.
    /// Why it holds: `inflate`'s doc comment ("which must come to `length`
    /// bytes", and a corrupt report thrown for any decode failure), its
    /// decode wrapped in that refusal, and its single exit, after the
    /// length check; the store's readers (`SnapshotStore.report(id:in:)`
    /// and the index, target and coverage reads) inflate whatever bytes a
    /// row holds.
    /// Why it might not: random bytes are sometimes DEFLATE and junk after
    /// a stream is ignored, so returning is no sign the bytes were a
    /// stored report; drawn bytes hold at most 64 and reports at most 512
    /// (assumed); the bytes are indexed from 0, as the store's rows give
    /// them (assumed bound: `inflate` traps on a `Data` slice whose
    /// `startIndex` isn't 0, since its input closure counts from 0, a
    /// latent defect awaiting a decision that no caller meets today). A
    /// trap or a hang fails the test whole.
    /// Oracle: postconditions; planted defects (in a scratch copy): the
    /// length compared with `>=` and with `<=`, the length check dropped,
    /// a negative length let through it, length 0 let through it ("length
    /// unknown"), the input closure reading past the bytes (a trap), and
    /// the decoder's own error passed on unwrapped, each detected in 20 of
    /// 20 runs; one page read is beyond its reports and left to the round
    /// trip.
    /// Tier: Strict (stop-ship).
    @Test(
        "any bytes inflate or throw a corrupt report at any length, and what inflates has the length asked for",
        .timeLimit(PBTBudget.timeLimit)
    )
    func inflateIsTotal() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.readRuns), input: CompressionGen.read) { input in
            PBTTrace.note(input)
            let deflated = Coded { try ReportCompression.deflate(input.report) }
            let bytes = input.bytes(deflated: (try? deflated.get()) ?? Data())
            let read = Coded { try ReportCompression.inflate(bytes, length: input.lengthRead) }
            tally.fire((try? read.get()) == nil ? Self.threw : Self.returned)
            if Self.readLabels(of: input).contains(Self.readsBackAtZero) {
                tally.fire(Self.readsBackAtZero)
            }
            if Self.checkRead(input, deflated: deflated, read: read) == false {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.readRequired, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a stored report with junk after it reads back at its length, the decoder stopping at its final block")
    func junkAfterStreamIgnored() throws {
        let input = CompressionReadCase(
            source: .stream(size: 300, content: .pattern(Array("{\"a\":1}".utf8)), damage: .junk([0xFF, 0x00, 0x03])),
            length: .exact
        )
        let deflated = Coded { try ReportCompression.deflate(input.report) }
        let read = Coded { try ReportCompression.inflate(input.bytes(deflated: try deflated.get()), length: 300) }

        #expect(Self.checkRead(input, deflated: deflated, read: read))
        #expect(try read.get() == input.report)
    }

    @Test(
        "bytes that aren't DEFLATE, and a stream cut short, throw a corrupt report at their own length",
        arguments: [
            CompressionReadCase(source: .bytes([0xFF, 0xFF]), length: .exact),
            CompressionReadCase(source: .bytes([0x07]), length: .value(1)),
            CompressionReadCase(
                source: .stream(size: 40, content: .noise(seed: 2), damage: .truncated(count: 9)),
                length: .exact
            )
        ]
    )
    func damagedBytesThrow(input: CompressionReadCase) {
        let deflated = Coded { try ReportCompression.deflate(input.report) }
        let bytes = input.bytes(deflated: (try? deflated.get()) ?? Data())
        let read = Coded { try ReportCompression.inflate(bytes, length: input.lengthRead) }

        #expect(Self.checkRead(input, deflated: deflated, read: read))
        #expect(Self.isCorruptReport(read))
    }

    @Test("planted defects' outputs fail the totality law")
    func readDefectsDetected() throws {
        let input = CompressionReadCase(
            source: .stream(size: 10, content: .pattern([0x61]), damage: .intact),
            length: .offBy(-1)
        )
        let deflated = try ReportCompression.deflate(input.report)

        #expect(Self.checkRead(input, deflated: .success(deflated), read: .failure(StoreError.corruptReport("9"))))
        #expect(Self.checkRead(input, deflated: .success(deflated), read: .success(Data(count: 9))))
        PlantedDefect.expectDetected("the length check dropped", sourceLocation: #_sourceLocation) {
            Self.checkRead(input, deflated: .success(deflated), read: .success(input.report))
        }
        PlantedDefect.expectDetected("the decoder's own error passed on", sourceLocation: #_sourceLocation) {
            Self.checkRead(input, deflated: .success(deflated), read: .failure(CocoaError(.fileReadCorruptFile)))
        }
        PlantedDefect.expectDetected("deflate throwing", sourceLocation: #_sourceLocation) {
            let failed = Coded.failure(CocoaError(.fileReadUnknown))
            return Self.checkRead(input, deflated: failed, read: failed)
        }
    }
}
