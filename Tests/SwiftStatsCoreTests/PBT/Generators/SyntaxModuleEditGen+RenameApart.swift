//
//  SyntaxModuleEditGen+RenameApart.swift
//  SwiftStatsCoreTests
//
//  The "name re-spelled in NFD" sub-branch's partner, for R2.6's planted
//  identities sorted in NFC rather than in code point order (design-v2
//  §6's R2.6 card, which plants "raw bytes": UTF-8's byte order is code
//  point order, so NFC is the order that departs from it). Two
//  identities order apart only when one is spelled outside NFC and the
//  other sorts between its two spellings, as `Zf` does between `Ze\u{301}ro`
//  and `Z\u{E9}ro`; a rename's names are drawn without regard to that, so
//  when the sub-branch's partner fires, a sibling of the slot spelled in
//  NFD (one of its target under its parent, or top-level with it) takes
//  the name that sorts between that slot's two spellings.
//

import PropertyBased

extension SyntaxModuleEditGen {
    /// When a sibling of a slot spelled in NFD takes the name between its
    /// two spellings.
    static let apartGiven = "a sibling named between an NFD name's two spellings"
    /// When two held types' identities, their target's name then their
    /// path, order one way by code points and the other in NFC.
    static let orderedApart = "two identities ordered apart by NFC"
    /// A refused partner's prefix, before the reason.
    static let apartRefused = "an NFD partner refused: "
    /// Why the partner can't fire: the slot spelled in NFD has no sibling
    /// free to rename.
    static let noSibling = "no sibling to rename"

    /// The name sorting between each of `nfdNames`' two spellings, by
    /// index: after the NFD one by code points, before the NFC one.
    static let apartNames = ["Caff", "Zf", "Olf", "Naj"]
    /// How often the partner fires when the sub-branch has given its name.
    static let apartRate: Float = 0.9

    /// The partner's choice: whether, and which sibling.
    static let apartPick = zip(Gen.bool(apartRate), Gen<Int>.value(in: picks)).map { fires, pick in
        Pick(fires: fires, pick: pick, name: 0)
    }

    /// Gives, if `pick` fires, `apartNames`' name at `index` to a sibling
    /// of the slot at `place`, among `held`, not yet renamed.
    static func giveApart(
        _ pick: Pick,
        index: Int,
        beside place: Int,
        held: [Int: SyntaxModuleDraft.Resolved],
        to renaming: inout Renaming
    ) {
        guard pick.fires, let named = held[place] else {
            return
        }
        let siblings = held.keys.sorted().filter { other in
            other != place && renaming.slots[other] == nil && renamable(other, held: held)
                && held[other]?.target == named.target && held[other]?.parent == named.parent
        }
        guard siblings.isEmpty == false else {
            renaming.labels.insert(apartRefused + noSibling)
            return
        }
        renaming.give(
            apartNames[index % apartNames.count],
            to: [siblings[pick.pick % siblings.count]],
            spelledBefore: nil,
            label: apartGiven,
            refused: apartRefused
        )
    }

    /// Whether two of `identities` order one way by their parts' code
    /// points and the other by Swift's `String`, in NFC.
    static func ordersApart(_ identities: [[String]]) -> Bool {
        identities.indices.contains { one in
            identities.indices.dropFirst(one + 1).contains { other in
                identities[one] != identities[other]
                    && precedes(identities[one], identities[other])
                        != identities[one].lexicographicallyPrecedes(identities[other])
            }
        }
    }
}
