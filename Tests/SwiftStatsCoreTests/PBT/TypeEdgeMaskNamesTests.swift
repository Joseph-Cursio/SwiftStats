import Testing

/// The walk's table of mask names, checked against M7b's design, §5.2 with
/// errata E10 and E17, by hand. Its author had not read `TypeEdgeMask` or
/// its tests; bit 17 came later, from one who had. Nothing here asks the
/// product for a name.
@Suite("Type edge mask names")
struct TypeEdgeMaskNamesTests {
    @Test("sixteen bits have a name, in order, and the reserved ones have none")
    func bits() {
        let bits = TypeEdgeMaskPBT.namedBits.map(\.bit)

        #expect(bits == Array(0...5) + Array(8...17))
        #expect(Set(TypeEdgeMaskPBT.namedBits.map(\.name)).count == bits.count)
    }

    @Test("a bit on each side of the reserved ones, the site bits and the last have the design's names", arguments: [
        (0, "edge"), (4, "foreignTarget"), (5, "nested"), (8, "implicit"), (9, "typeMention"),
        (10, "siteQualifier"), (11, "siteSignature"), (12, "siteExtensionHead"), (13, "sitePlain"),
        (14, "memberCase"), (15, "member"), (16, "siteAttributeName"), (17, "siteForeignPlain")
    ])
    func names(bit: Int, name: String) {
        #expect(TypeEdgeMaskPBT.namedBits.first { $0.bit == bit }?.name == name)
    }
}
