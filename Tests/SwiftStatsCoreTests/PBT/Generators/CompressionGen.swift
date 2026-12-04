//
//  CompressionGen.swift
//  SwiftStatsCoreTests
//
//  Reports and bytes for the properties of stored reports' compression
//  (`ReportCompression`, PRD §9). `inflate` reads its output a page at a
//  time, 64 KiB, so a report's length is drawn around the page: none, under
//  a page, a page and a byte either side of one and of two, and past a
//  page up to four. Its content is noise or a repeated pattern
//  (`CompressionContent`), so the deflated bytes, read in turn, cross a
//  page too or stay a few bytes long. The wrong length is a byte off as
//  often as it is farther off, 0 or at an end of `Int`, and twice as often
//  the whole pages below the report: 0 and whole pages are drawn on
//  purpose, since a shift lands on one about once in 65,535 draws, and
//  they are the lengths a shortcut would let through ("length unknown",
//  or a read that stops once it has the length). For
//  the totality property, short reports' deflated bytes, damaged or not,
//  outnumber bytes drawn at random two to one, and the length is the
//  source's own four times in nine and 0 twice in nine. Every branch is
//  total (no filter, so nothing is rejected), and lists are ordered
//  simplest first.
//

import Foundation
import PropertyBased

/// Generators of reports and bytes for the compression properties.
enum CompressionGen {
    /// The page `inflate` reads at a time (forced: `ReportCompression`'s
    /// private `pageSize`, 1 << 16).
    static let page = 1 << 16
    /// The most pages a report holds (assumed: four pages cross the page
    /// three times, enough for a loop that stops early; a stored report
    /// can be longer).
    static let mostPages = 4
    /// The longest report the round trip draws.
    static let largestSize = mostPages * page
    /// The pages whose boundaries lengths are drawn at: one and two.
    static let boundaryPages = 2
    /// The lengths at a page boundary: a page and a byte either side, and
    /// the same at two pages.
    static let boundarySizes = (1...boundaryPages).flatMap { pages in
        [pages * page - 1, pages * page, pages * page + 1]
    }
    /// The least amount a wrong length is farther off than a byte.
    static let leastFartherShift = 2
    /// How many bytes a pattern holds (assumed: a short run, so a pattern
    /// deflates to a few bytes).
    static let patternLengths = 1...16
    /// The longest report the totality property deflates (assumed: a few
    /// DEFLATE blocks' worth, so a flipped bit can land past the first).
    static let largestReadSize = 512
    /// How many bytes drawn at random hold (assumed: random bytes rarely
    /// decode, and more don't decode more often).
    static let randomByteCounts = 0...64
    /// How many junk bytes follow a stream.
    static let junkCounts = 1...16
    /// The largest amount a length is off by, either way, in the totality
    /// property (assumed: a few pages of a short report).
    static let largestOffset = 4_096
    /// The largest byte index a flip or a cut draws; it is taken modulo
    /// the bytes' count.
    static let largestIndex = 1_024
    /// The bits of a byte, numbered from the least significant.
    static let bits = 0...7

    /// Weight of the lengths under a page.
    static let underPageWeight = 3.0
    /// Weight of the lengths at a page boundary.
    static let boundaryWeight = 2.0
    /// Weight of the lengths past a page.
    static let pastPageWeight = 2.0
    /// Weight of the empty report.
    static let emptyWeight = 1.0
    /// Weight of each kind of content, and of each kind of wrong length.
    static let kindWeight = 1.0
    /// Weight of the whole pages below a report among the wrong lengths:
    /// twice a kind's, since only a report past a page has a whole page
    /// below it, so the round trip reads one at a whole number of pages
    /// below often enough to require (see `CompressionGenTests`).
    static let wholePagesWeight = 2.0
    /// Weight of a report's deflated bytes among the totality property's
    /// sources.
    static let streamWeight = 2.0
    /// Weight of the source's own length among the totality property's
    /// lengths.
    static let exactWeight = 4.0
    /// Weight of length 0 among the totality property's lengths: twice a
    /// kind's, so an intact or junk-followed stream of a report is read
    /// at 0 often enough to require (62 of `CompressionGenTests`' 1,000
    /// draws).
    static let zeroWeight = 2.0

    /// A report's length: none, under a page, at a page boundary or past a
    /// page.
    static let size = Gen.frequency(
        (emptyWeight, Gen.always(0)),
        (underPageWeight, Gen<Int>.value(in: 1...(page - 1))),
        (boundaryWeight, Pick.element(of: boundarySizes)),
        (pastPageWeight, Gen<Int>.value(in: (boundaryPages * page + 1)...largestSize))
    )

    /// A report's content: noise from a seed, or a repeated pattern.
    static let content = Gen.frequency(
        (kindWeight, Gen<UInt64>.value().map(CompressionContent.noise)),
        (kindWeight, Gen<UInt8>.value().array(of: patternLengths).map(CompressionContent.pattern))
    )

    /// How a wrong length differs from the right one: a byte either way,
    /// farther either way (up to a page), to 0, to the whole pages below,
    /// or an end of `Int`.
    static let shift = Gen.frequency(
        (kindWeight, Pick.element(of: [CompressionCase.Shift.fewer(1), .more(1)])),
        (
            kindWeight,
            zip(Gen.bool, Gen<Int>.value(in: leastFartherShift...page)).map { isMore, amount in
                isMore ? CompressionCase.Shift.more(amount) : .fewer(amount)
            }
        ),
        (kindWeight, Gen.always(CompressionCase.Shift.toZero)),
        (wholePagesWeight, Gen.always(CompressionCase.Shift.wholePagesBelow)),
        (kindWeight, Pick.element(of: [CompressionCase.Shift.lowest, .highest]))
    )

    /// The round trip's input.
    static let roundTrip = zip(size, content, shift).map { size, content, shift in
        CompressionCase(size: size, content: content, shift: shift)
    }

    /// What is done to a short report's deflated bytes.
    static let damage = Gen.frequency(
        (kindWeight, Gen.always(CompressionReadCase.Damage.intact)),
        (kindWeight, Gen<UInt8>.value().array(of: junkCounts).map(CompressionReadCase.Damage.junk)),
        (kindWeight, Gen<Int>.value(in: 0...largestIndex).map(CompressionReadCase.Damage.truncated)),
        (
            kindWeight,
            zip(Gen<Int>.value(in: 0...largestIndex), Gen<Int>.value(in: bits)).map { index, bit in
                CompressionReadCase.Damage.flip(index: index, bit: bit)
            }
        )
    )

    /// Where the totality property's bytes come from.
    static let source = Gen.frequency(
        (kindWeight, Gen<UInt8>.value().array(of: randomByteCounts).map(CompressionReadCase.Source.bytes)),
        (
            streamWeight,
            zip(Gen<Int>.value(in: 0...largestReadSize), content, damage).map { size, content, damage in
                CompressionReadCase.Source.stream(size: size, content: content, damage: damage)
            }
        )
    )

    /// The length the totality property inflates at: the source's own, 0,
    /// a little off the source's own, any length near zero, or an end of
    /// `Int`.
    static let length = Gen.frequency(
        (exactWeight, Gen.always(CompressionReadCase.Length.exact)),
        (zeroWeight, Gen.always(CompressionReadCase.Length.value(0))),
        (kindWeight, Gen<Int>.value(in: -largestOffset...largestOffset).map(CompressionReadCase.Length.offBy)),
        (kindWeight, Gen<Int>.value(in: -largestOffset...largestOffset).map(CompressionReadCase.Length.value)),
        (kindWeight, Pick.element(of: [CompressionReadCase.Length.lowest, .highest]))
    )

    /// The totality property's input.
    static let read = zip(source, length).map { source, length in
        CompressionReadCase(source: source, length: length)
    }
}
