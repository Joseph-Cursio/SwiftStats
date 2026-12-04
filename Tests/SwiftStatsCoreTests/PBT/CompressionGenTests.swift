import Foundation
import PropertyBased
import Testing

/// What the compression generators draw (design D14): from a fixed seed,
/// a thousand round-trip cases reach each class of P12.1's round trip an
/// exact number of times (reports empty, under a page, whole pages, a byte
/// from a page boundary, past a page as noise or as a pattern; wrong
/// lengths below, above, a byte off, 0 and a whole number of pages below),
/// and a thousand totality cases reach each class of its input (bytes
/// drawn at random, streams intact, with junk, cut short or with a bit
/// flipped, an intact or junk-followed stream at its report's length and
/// at 0, negative and extreme lengths). The
/// classes are read from the cases, never by deflating or inflating. The
/// counts hold under this engine's generator code and this standard
/// library; a change to either, or to a range or weight in
/// `CompressionGen`, redraws them.
@Suite("Compression generators")
struct CompressionGenTests {
    /// The draws each meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 1
    /// The fixed seed the meta-tests draw from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    @Test("a thousand round-trip cases reach each class of the round trip an exact number of times")
    func roundTripClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let input = try CompressionGen.roundTrip.run(using: &random, limit: Self.attempts)
            for label in ReportCompressionPBT.roundTripLabels(of: input) {
                counts[label, default: 0] += 1
            }

            #expect(input.wrongLength != input.size)
            #expect((0...CompressionGen.largestSize).contains(input.size))
        }

        #expect(counts == [
            "a pattern past a page": 203,
            "a report a byte from a page boundary": 173,
            "a report a whole number of pages long": 59,
            "a report past a page": 430,
            "a report under a page": 413,
            "a wrong length a byte off": 167,
            "a wrong length a whole number of pages below": 163,
            "a wrong length above": 311,
            "a wrong length below": 689,
            "a wrong length of 0": 277,
            "an empty report": 129,
            "noise past a page": 227
        ])
    }

    @Test("a thousand totality cases reach each class of its input an exact number of times")
    func readClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let input = try CompressionGen.read.run(using: &random, limit: Self.attempts)
            for label in ReportCompressionPBT.readLabels(of: input) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "Int.max or Int.min": 115,
            "a negative length": 169,
            "a stream cut short": 163,
            "a stream with a bit flipped": 168,
            "a stream with junk after it": 150,
            "an intact or junk-followed stream at its own length": 142,
            "an intact or junk-followed stream of a report read at 0": 62,
            "an intact stream": 154,
            "bytes drawn at random": 365,
            "read at the source's own length": 443
        ])
    }
}
