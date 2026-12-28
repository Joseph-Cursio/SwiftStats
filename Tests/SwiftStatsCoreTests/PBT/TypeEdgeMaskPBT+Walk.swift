//
//  TypeEdgeMaskPBT+Walk.swift
//  SwiftStatsCoreTests
//
//  The bits of a type edge's mask and their names, spelled out one by one
//  so that the walk over the masks has names to compare the product's with.
//
//  Written from M7b's design, §5.2 with erratum E10, and the type
//  signatures; its author had not read `TypeEdgeMask`, its tests or
//  `TypeEdgeMaskModel`. Bit 17, erratum E17's, was added later from §5.2's
//  row by an author who had read all three.
//

/// The table of the mask's names.
extension TypeEdgeMaskPBT {
    /// Each bit that means something and its name, from the lowest. Bits 6,
    /// 7 and 18 onwards are reserved and have none. The last two are errata
    /// E10's and E17's, so a mask spells `siteAttributeName` and then
    /// `siteForeignPlain` last.
    private static let table = """
        0 edge
        1 sameTarget
        2 otherTarget
        3 ownerTarget
        4 foreignTarget
        5 nested
        8 implicit
        9 typeMention
        10 siteQualifier
        11 siteSignature
        12 siteExtensionHead
        13 sitePlain
        14 memberCase
        15 member
        16 siteAttributeName
        17 siteForeignPlain
        """

    /// The table's rows, in its order.
    static let namedBits: [(bit: Int, name: String)] = table.split(separator: "\n").compactMap { row in
        let words = row.split(separator: " ")
        guard let first = words.first, let last = words.last, let bit = Int(first) else {
            return nil
        }
        return (bit: bit, name: String(last))
    }
}
