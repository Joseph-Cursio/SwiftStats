import Compression
import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of stored reports' compression (design §4.5,
/// `ReportCompression`; PRD §9 stores a report deflate-compressed, and
/// `ReportCompression.swift`'s header names the format raw DEFLATE, RFC
/// 1951): a report deflates to raw DEFLATE, and inflating its deflated
/// bytes at its length gives it back, past the 64 KiB page `inflate`
/// reads at a time too, while any other length throws (P12.1, the round
/// trip); and bytes of any kind, at any length, inflate or throw
/// `StoreError.corruptReport`, and what inflates has exactly the length
/// asked for (P12.1, totality). Random bytes are sometimes DEFLATE and
/// junk after a stream is ignored, so "bytes that aren't DEFLATE throw"
/// is no law: only the length check refuses for sure. No example suite
/// covers `ReportCompression` directly (the store's suites read reports
/// back through it); each property here has its own examples, calling
/// its shared check, and meta-tests that feed a planted defect's output
/// to that check. It parses nothing.
@Suite("Report compression: properties", .tags(.pbt))
struct ReportCompressionPBT {
    /// What deflating or inflating gives.
    typealias Coded = Result<Data, any Error>

    /// The round trip's base runs: the engine's 100. A run deflates and
    /// inflates up to four pages twice, about a millisecond each. The
    /// rarest class it requires, a wrong length a whole number of pages
    /// below, came in 163 of `CompressionGenTests`' 1,000 draws; design
    /// D14: `(1 - 0.163)^100`, about 2 * 10^-8, is the chance a run misses
    /// it.
    static let roundTripRuns = 100
    /// What the round trip's tally counts for an empty report.
    static let empty = "an empty report"
    /// What it counts for a report under a page.
    static let underPage = "a report under a page"
    /// What it counts for a report a whole number of pages long.
    static let wholePages = "a report a whole number of pages long"
    /// What it counts for a report a byte from a page boundary.
    static let byteFromBoundary = "a report a byte from a page boundary"
    /// What it counts for a report past a page.
    static let pastPage = "a report past a page"
    /// What it counts for noise past a page, whose deflated bytes pass a
    /// page too.
    static let noisePastPage = "noise past a page"
    /// What it counts for a pattern past a page, a few deflated bytes
    /// inflating to pages.
    static let patternPastPage = "a pattern past a page"
    /// What it counts for a wrong length below the report's.
    static let wrongBelow = "a wrong length below"
    /// What it counts for a wrong length above the report's.
    static let wrongAbove = "a wrong length above"
    /// What it counts for a wrong length a byte off.
    static let wrongByOne = "a wrong length a byte off"
    /// What it counts for a wrong length of 0, a non-empty report read as
    /// if it had none.
    static let wrongZero = "a wrong length of 0"
    /// What it counts for a wrong length a whole number of pages, more
    /// than none, below the report's: where a read that stopped once it
    /// had the length would stop, at a page's end.
    static let wrongWholePages = "a wrong length a whole number of pages below"
    /// The classes the round trip must reach.
    static let roundTripAntecedents = [
        pastPage, noisePastPage, patternPastPage, wrongBelow, wrongAbove, wrongByOne, wrongZero, wrongWholePages
    ]

    /// The classes `input` falls in.
    static func roundTripLabels(of input: CompressionCase) -> [String] {
        let page = CompressionGen.page
        let size = input.size
        let isNoise = if case .noise = input.content { true } else { false }
        let wrong = input.wrongLength
        return [
            (size == 0, empty),
            (size > 0 && size < page, underPage),
            (size > 0 && size.isMultiple(of: page), wholePages),
            (size > 1 && [1, page - 1].contains(size % page), byteFromBoundary),
            (size > page, pastPage),
            (size > page && isNoise, noisePastPage),
            (size > page && isNoise == false, patternPastPage),
            (input.wrongLength < size, wrongBelow),
            (input.wrongLength > size, wrongAbove),
            ([.fewer(1), .more(1)].contains(input.shift), wrongByOne),
            (wrong == 0, wrongZero),
            (wrong > 0 && wrong < size && wrong.isMultiple(of: page), wrongWholePages)
        ]
        .filter(\.0)
        .map(\.1)
    }

    /// Records an issue naming `subject`, in ASCII, for each law in `laws`
    /// that fails; whether all hold.
    static func holds(_ laws: [(holds: Bool, law: String)], subject: String) -> Bool {
        for law in laws where law.holds == false {
            Issue.record(Comment(rawValue: PBTTrace.ascii("\(subject) fails: it \(law.law)")))
        }
        return laws.allSatisfy(\.holds)
    }

    /// `deflated` decoded by Compression's one-shot decoder, which
    /// `inflate` doesn't use, into room for one byte more than `expected`
    /// bytes, or `nil` when it decodes nothing though `expected` isn't 0.
    static func oneShotDecoded(_ deflated: Data, expected: Int) -> Data? {
        let capacity = expected + 1
        var output = [UInt8](repeating: 0, count: capacity)
        let written = deflated.withUnsafeBytes { source in
            output.withUnsafeMutableBufferPointer { destination in
                guard let input = source.bindMemory(to: UInt8.self).baseAddress,
                      let room = destination.baseAddress else {
                    return 0
                }
                return compression_decode_buffer(room, capacity, input, deflated.count, nil, COMPRESSION_ZLIB)
            }
        }
        return written == 0 && expected != 0 ? nil : Data(output.prefix(written))
    }

    /// Whether `read` is the refusal `inflate`'s doc comment names for any
    /// decode failure, a wrong length among them: a thrown
    /// `StoreError.corruptReport`. `SnapshotStore.report(id:in:)` and
    /// `storedWarnings(id:in:)` pass it on unwrapped, so both read damaged
    /// bytes as a corrupt report only because `inflate` throws it; through
    /// `storedWarnings`, a rescan then refuses them as damaged held
    /// coverage or mutation results (PRD §7.8).
    static func isCorruptReport(_ read: Coded) -> Bool {
        guard case .failure(let error) = read, case StoreError.corruptReport = error else {
            return false
        }
        return true
    }

    /// Whether `deflated`, `back` and `misread`, what `ReportCompression`
    /// gives for `data` (`input`'s report), hold the round trip's laws:
    /// deflating doesn't throw, and gives raw DEFLATE, which Compression's
    /// one-shot decoder reads back as `data`; inflating at `data`'s length
    /// gives `data`; and inflating at `input`'s wrong length throws
    /// `StoreError.corruptReport`. Records an issue for each law that
    /// fails.
    static func checkRoundTrip(
        _ input: CompressionCase,
        data: Data,
        deflated: Coded,
        back: Coded,
        misread: Coded
    ) -> Bool {
        let bytes = try? deflated.get()
        let decoded = bytes.flatMap { oneShotDecoded($0, expected: data.count) }
        let backCount = (try? back.get()).map { "\($0.count) bytes" } ?? "a throw"
        return holds(
            [
                (bytes != nil, "throws deflating"),
                (bytes == nil || decoded == data, "deflates to bytes that aren't raw DEFLATE of the report"),
                ((try? back.get()) == data, "reads back as \(backCount), not the report"),
                (isCorruptReport(misread), "doesn't refuse \(input.wrongLength) bytes as a corrupt report")
            ],
            subject: input.testDescription
        )
    }

    // MARK: P12.1, the round trip

    /// Invariant: inflating a report's deflated bytes at its length gives
    /// it back, past the 64 KiB page too, the deflated bytes are raw
    /// DEFLATE, and any other length throws.
    /// Why it holds: `ReportCompression.swift`'s header (raw DEFLATE, the
    /// uncompressed length recorded "to check against"); `inflate`'s doc
    /// comment ("which must come to `length` bytes") and its page loop.
    /// Why it might not: reports hold at most four pages (assumed), noise
    /// or a short pattern repeated; the deflated bytes are indexed from 0,
    /// as the store's rows give them, and a slice whose `startIndex` isn't
    /// 0 is left to an example; the format is judged by Compression's
    /// one-shot decoder, the same library, not an independent DEFLATE
    /// reader; the refusal's type is today's code, not a documented rule.
    /// Oracle: round trip, the one-shot decoder for the format, and the
    /// length guard's `StoreError.corruptReport`; planted defects (in a
    /// scratch copy): one page read (`while` to `if`), the length compared
    /// with `>=` and with `<=`, the length check dropped, a negative length
    /// let through it, length 0 let through it ("length unknown"), the
    /// read stopped once it has the length (at once, or after a page),
    /// `finalize` dropped from `deflate`, and the input closure reading
    /// past the bytes (a trap), each detected in 20 of 20 runs.
    /// Tier: Strict (stop-ship).
    @Test(
        "a report reads back from its deflated bytes at its length, past a page too, and at no other",
        .timeLimit(PBTBudget.timeLimit)
    )
    func roundTripGivesTheReportBack() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.roundTripRuns), input: CompressionGen.roundTrip) { input in
            PBTTrace.note(input)
            Self.roundTripLabels(of: input).forEach(tally.fire)
            let data = input.data
            let deflated = Coded { try ReportCompression.deflate(data) }
            let bytes = (try? deflated.get()) ?? Data()
            let back = Coded { try ReportCompression.inflate(bytes, length: data.count) }
            let misread = Coded { try ReportCompression.inflate(bytes, length: input.wrongLength) }
            if Self.checkRoundTrip(input, data: data, deflated: deflated, back: back, misread: misread) == false {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.roundTripAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("an empty report deflates to DEFLATE's empty final block and reads back, refusing a byte more")
    func emptyReportReadsBack() throws {
        let input = CompressionCase(size: 0, content: .pattern([0]), shift: .more(1))
        let deflated = Coded { try ReportCompression.deflate(input.data) }
        let bytes = try deflated.get()
        let back = Coded { try ReportCompression.inflate(bytes, length: 0) }
        let misread = Coded { try ReportCompression.inflate(bytes, length: input.wrongLength) }

        #expect(Self.checkRoundTrip(input, data: input.data, deflated: deflated, back: back, misread: misread))
        #expect(bytes == Data([0x03, 0x00]))
    }

    @Test(
        "a page of noise, and a pattern a byte past a page, read back and refuse a byte off",
        arguments: [
            CompressionCase(size: CompressionGen.page, content: .noise(seed: 0), shift: .fewer(1)),
            CompressionCase(size: CompressionGen.page + 1, content: .pattern([0x7B, 0x22, 0x7D]), shift: .more(1))
        ]
    )
    func pageBoundaryReadsBack(input: CompressionCase) throws {
        let data = input.data
        let deflated = Coded { try ReportCompression.deflate(data) }
        let bytes = try deflated.get()
        let back = Coded { try ReportCompression.inflate(bytes, length: data.count) }
        let misread = Coded { try ReportCompression.inflate(bytes, length: input.wrongLength) }

        #expect(Self.checkRoundTrip(input, data: data, deflated: deflated, back: back, misread: misread))
        #expect(data.count == input.size)
    }

    @Test(
        "a report under a page, and noise a byte past a page, read back and refuse length 0",
        arguments: [
            CompressionCase(size: 3, content: .pattern([0x7B, 0x7D]), shift: .toZero),
            CompressionCase(size: CompressionGen.page + 1, content: .noise(seed: 3), shift: .toZero)
        ]
    )
    func zeroLengthRefused(input: CompressionCase) throws {
        let data = input.data
        let deflated = Coded { try ReportCompression.deflate(data) }
        let bytes = try deflated.get()
        let back = Coded { try ReportCompression.inflate(bytes, length: data.count) }
        let misread = Coded { try ReportCompression.inflate(bytes, length: input.wrongLength) }

        #expect(Self.checkRoundTrip(input, data: data, deflated: deflated, back: back, misread: misread))
        #expect(input.wrongLength == 0)
    }

    @Test(
        "a pattern two pages and a byte long, and noise two pages long, refuse the whole pages below them",
        arguments: [
            CompressionCase(
                size: 2 * CompressionGen.page + 1,
                content: .pattern([0x7B, 0x22, 0x7D]),
                shift: .wholePagesBelow
            ),
            CompressionCase(size: 2 * CompressionGen.page, content: .noise(seed: 4), shift: .wholePagesBelow)
        ]
    )
    func wholePagesBelowRefused(input: CompressionCase) throws {
        let data = input.data
        let deflated = Coded { try ReportCompression.deflate(data) }
        let bytes = try deflated.get()
        let back = Coded { try ReportCompression.inflate(bytes, length: data.count) }
        let misread = Coded { try ReportCompression.inflate(bytes, length: input.wrongLength) }

        #expect(Self.checkRoundTrip(input, data: data, deflated: deflated, back: back, misread: misread))
        #expect([2 * CompressionGen.page, CompressionGen.page].contains(input.wrongLength))
    }

    @Test(
        "noise past a page reads back from a slice of larger data, its startIndex not 0, and refuses a byte more"
    )
    func sliceReadsBack() throws {
        let input = CompressionCase(size: CompressionGen.page + 1, content: .noise(seed: 5), shift: .more(1))
        let data = input.data
        let deflated = Coded { try ReportCompression.deflate(data) }
        let whole = Data([0xFF, 0xFF]) + (try deflated.get()) + Data([0xFF])
        let bytes = whole.dropFirst(2).dropLast()
        let back = Coded { try ReportCompression.inflate(bytes, length: data.count) }
        let misread = Coded { try ReportCompression.inflate(bytes, length: input.wrongLength) }

        #expect(Self.checkRoundTrip(input, data: data, deflated: deflated, back: back, misread: misread))
        #expect(bytes.startIndex == 2)
        #expect(bytes.count > CompressionGen.page)
    }

    @Test("planted defects' outputs fail the round trip's laws")
    func roundTripDefectsDetected() throws {
        let input = CompressionCase(size: CompressionGen.page + 1, content: .noise(seed: 1), shift: .fewer(1))
        let data = input.data
        let bytes = try ReportCompression.deflate(data)
        let deflated = Coded.success(bytes)
        let refused = Coded.failure(StoreError.corruptReport("expected \(input.wrongLength) bytes"))

        #expect(Self.checkRoundTrip(input, data: data, deflated: deflated, back: .success(data), misread: refused))
        PlantedDefect.expectDetected("one page read", sourceLocation: #_sourceLocation) {
            Self.checkRoundTrip(
                input,
                data: data,
                deflated: deflated,
                back: .success(data.prefix(CompressionGen.page)),
                misread: refused
            )
        }
        PlantedDefect.expectDetected("a wrong length read", sourceLocation: #_sourceLocation) {
            Self.checkRoundTrip(input, data: data, deflated: deflated, back: .success(data), misread: .success(data))
        }
        PlantedDefect.expectDetected("another error for a wrong length", sourceLocation: #_sourceLocation) {
            Self.checkRoundTrip(
                input,
                data: data,
                deflated: deflated,
                back: .success(data),
                misread: .failure(CocoaError(.fileReadCorruptFile))
            )
        }
        PlantedDefect.expectDetected("the report stored uncompressed", sourceLocation: #_sourceLocation) {
            Self.checkRoundTrip(input, data: data, deflated: .success(data), back: .success(data), misread: refused)
        }
        PlantedDefect.expectDetected("the deflated bytes cut short", sourceLocation: #_sourceLocation) {
            Self.checkRoundTrip(
                input,
                data: data,
                deflated: .success(bytes.dropLast()),
                back: .success(data),
                misread: refused
            )
        }
    }
}
