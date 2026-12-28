//
//  TypeEdgeMaskPBT+WalkLaws.swift
//  SwiftStatsCoreTests
//
//  The walk over every mask of the sixteen named bits (M7b, design §5.2
//  with errata E10 and E17): a mask is spelled as its bits' names in bit order,
//  names read back in any order give the mask, a reserved bit is told and
//  never named, and any other name reads as no mask. The names come from
//  the table in `+Walk`, whose author hadn't read `TypeEdgeMask`, but for
//  bit 17's. With meta-tests feeding planted defects' readings to the
//  walk's check.
//

@testable import SwiftStatsCore
import Testing

extension TypeEdgeMaskPBT {
    /// What the product says of one mask.
    struct MaskReading {
        /// The mask, raw.
        let rawValue: Int
        /// Its names.
        let names: [String]
        /// The mask its names read back as, raw.
        let read: Int?
        /// The mask its names read back as last to first, raw.
        let readReversed: Int?
        /// Whether it holds a reserved bit.
        let hasReservedBits: Bool

        /// The reading of the mask `rawValue`.
        init(_ rawValue: Int) {
            let mask = TypeEdgeMask(rawValue: rawValue)
            self.init(rawValue: rawValue, names: mask.names, hasReservedBits: mask.hasReservedBits)
        }

        /// The reading of a mask spelled `names`.
        init(rawValue: Int, names: [String], hasReservedBits: Bool) {
            self.rawValue = rawValue
            self.names = names
            read = TypeEdgeMask(names: names)?.rawValue
            readReversed = TypeEdgeMask(names: names.reversed())?.rawValue
            self.hasReservedBits = hasReservedBits
        }
    }

    /// The walk's groups of masks. Forced, with `groupSize`: the two give
    /// every mask of the sixteen bits once.
    static let maskGroups = 256
    /// The masks in a group.
    static let groupSize = 256
    /// The bits without a name (design §5.2): 6 and 7, and from 18 to
    /// the sign bit.
    static let reservedBits = Array(firstReserved...secondReserved) + Array(reservedFrom..<Int.bitWidth)
    /// The two reserved bits below the named ones, and the first past them.
    private static let (firstReserved, secondReserved, reservedFrom) = (6, 7, 18)
    /// Names no mask has.
    static let unknownNames = ["", "Edge", "sitePlain ", "reserved", "bit6", "siteattributename", "attributeName"]

    /// The mask that holds the table's bit at each place set in `places`.
    static func rawMask(_ places: Int) -> Int {
        namedBits.enumerated().reduce(0) { mask, entry in
            places & (1 << entry.offset) == 0 ? mask : mask | 1 << entry.element.bit
        }
    }

    /// Whether each of `readings` is the table's: the set bits' names in bit
    /// order, read back as the mask in either order when no bit is
    /// reserved, and a reserved bit told exactly when there is one. Records
    /// an issue naming the masks that aren't.
    static func checkNames(_ readings: [MaskReading]) -> Bool {
        let named = namedBits.reduce(0) { $0 | 1 << $1.bit }
        let wrong = { (holds: (MaskReading) -> Bool) in
            readings.filter { holds($0) == false }.map { "\($0.rawValue) \($0.names)" }
        }
        let spelled = wrong { reading in
            reading.names == namedBits.filter { reading.rawValue & (1 << $0.bit) != 0 }.map(\.name)
        }
        let read = wrong { reading in
            reading.read == reading.rawValue & named && reading.readReversed == reading.read
        }
        let told = wrong { $0.hasReservedBits == ($0.rawValue & ~named != 0) }
        return FunctionIdentityPBT.holds(
            [
                (spelled.isEmpty, "spells masks apart from the table: \(spelled.joined(separator: "; "))"),
                (read.isEmpty, "reads names back as another mask: \(read.joined(separator: "; "))"),
                (told.isEmpty, "is wrong about reserved bits: \(told.joined(separator: "; "))")
            ],
            subject: "the mask's names"
        )
    }

    /// Invariant: each of the 65,536 masks of the sixteen bits is spelled
    /// as its bits' names in bit order, and the names, in that order and
    /// reversed, read back as the mask; none holds a reserved bit.
    /// Why it holds: design §5.2's table, errata E10 and E17
    /// (`siteAttributeName` is bit 16 and `siteForeignPlain` bit 17, so
    /// last) and §5.4 (a mask is spelled in bit order).
    /// Why it might not: a name given twice, out of order or missing.
    /// Oracle: reference, a table of bits and names written from §5.2;
    /// planted defects: the names sorted, a mask blind to bit 7
    /// (meta-test), bit 17 reserved, `siteForeignPlain` not last.
    /// Tier: Strict (stop-ship).
    @Test(
        "every mask of the sixteen bits is spelled as their names in bit order, which read back as the mask",
        .timeLimit(PBTBudget.timeLimit),
        arguments: 0..<maskGroups
    )
    func maskNamesRoundTrip(group: Int) {
        let readings = (0..<Self.groupSize).map { MaskReading(Self.rawMask(group * Self.groupSize + $0)) }

        #expect(Self.checkNames(readings))
    }

    @Test("a reserved bit, alone, beside each named bit or beside all, is told and never named")
    func reservedBitsAreTold() {
        let all = Self.namedBits.reduce(0) { $0 | 1 << $1.bit }
        let others = [0, all] + Self.namedBits.map { 1 << $0.bit }
        let readings = Self.reservedBits.flatMap { bit in others.map { MaskReading($0 | 1 << bit) } }

        #expect(Self.namedBits.count + Self.reservedBits.count == Int.bitWidth)
        #expect(Self.checkNames(readings))
    }

    @Test("a name no bit has reads as no mask, alone or beside one that has")
    func unknownNamesReadAsNone() {
        for name in Self.unknownNames {
            #expect(TypeEdgeMask(names: [name]) == nil)
            #expect(TypeEdgeMask(names: ["edge", name]) == nil)
        }
        #expect(TypeEdgeMask(names: [])?.rawValue == 0)
    }

    @Test("a planted defect's readings fail the walk's law")
    func nameDefectsDetected() {
        let mask = Self.rawMask((1 << Self.namedBits.count) - 1)
        let names = TypeEdgeMask(rawValue: mask).names
        let sorted = MaskReading(rawValue: mask, names: names.sorted(), hasReservedBits: false)
        let blind = MaskReading(rawValue: mask | 1 << Self.secondReserved, names: names, hasReservedBits: false)

        PlantedDefect.expectDetected("the names sorted by name", sourceLocation: #_sourceLocation) {
            Self.checkNames([sorted])
        }
        PlantedDefect.expectDetected("a mask blind to bit 7", sourceLocation: #_sourceLocation) {
            Self.checkNames([blind])
        }
    }
}
