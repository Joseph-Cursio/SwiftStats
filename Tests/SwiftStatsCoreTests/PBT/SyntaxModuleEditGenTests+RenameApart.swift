//
//  SyntaxModuleEditGenTests+RenameApart.swift
//  SwiftStatsCoreTests
//
//  The drafted package edit generator's examples on the NFD sub-branch's
//  partner (`SyntaxModuleEditGen+RenameApart`): a sibling of the slot
//  spelled in NFD takes the name between its two spellings, so the two
//  identities order apart by NFC; a slot with no sibling gets none; and
//  the class compares whole identities, its target's name first.
//

import Testing

extension SyntaxModuleEditGenTests {
    /// The rename of `draft` giving `nfdNames`' name at `name` in NFD to
    /// the open slot `pick` picks, its partner fired.
    static func apart(_ draft: SyntaxModuleDraft, pick: Int, name: Int) -> SyntaxModuleEdit {
        let nfd = SyntaxModuleEditGen.Pick(fires: true, pick: pick, name: name)
        var draw = Self.draw(pool: [:], shared: .unfired, nfd: nfd)
        draw.apart = SyntaxModuleEditGen.Pick(fires: true, pick: 0, name: 0)
        return SyntaxModuleEditGen.rename(draft, draw)
    }

    @Test("the NFD sub-branch's partner names a sibling between the NFD name's spellings, or refuses without one")
    func apartNamesASiblingBetweenTheSpellings() {
        let siblings = Self.apart(Self.handBuilt(parents: [0: 0, 1: 1], references: []), pick: 0, name: 1)
        let lone = Self.apart(Self.handBuilt(parents: [0: 0, 1: 0, 2: 2], references: []), pick: 1, name: 1)

        #expect(siblings.names.slots == [0: "Ze\u{301}ro", 1: "Zf"])
        #expect(siblings.labels.contains(SyntaxModuleEditGen.apartGiven))
        #expect(siblings.labels.contains(SyntaxModuleEditGen.orderedApart))
        #expect(lone.names.slots == [1: "Ze\u{301}ro"])
        #expect(lone.labels.contains(SyntaxModuleEditGen.apartRefused + SyntaxModuleEditGen.noSibling))
        #expect(lone.labels.contains(SyntaxModuleEditGen.orderedApart) == false)
    }

    @Test("identities order apart by NFC only when code points and NFC disagree on their first differing part")
    func identitiesOrderApartPartByPart() {
        let nfd = "Ze\u{301}ro"

        #expect(SyntaxModuleEditGen.ordersApart([["Alpha", nfd], ["Alpha", "Zf"]]))
        #expect(SyntaxModuleEditGen.ordersApart([["Alpha", "\(nfd).Core"], ["Alpha", "Zf.Core"]]))
        #expect(SyntaxModuleEditGen.ordersApart([["Alpha", "Zf"], ["Beta", nfd]]) == false)
        #expect(SyntaxModuleEditGen.ordersApart([["Alpha", nfd], ["Alpha", "Zd"]]) == false)
        #expect(SyntaxModuleEditGen.ordersApart(SyntaxModuleEditGen.apartNames.indices.map { index in
            ["Alpha", SyntaxModuleEditGen.nfdNames[index].nfd]
        } + SyntaxModuleEditGen.apartNames.map { ["Alpha", $0] }))
    }
}
