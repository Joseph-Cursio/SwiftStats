@testable import SwiftStatsCore
import Testing

/// A chain's middle part as a qualifier (M7b, design §5.3, erratum E6):
/// `Middle` in `Outer.Middle.Inner` qualifies `Inner` in a type and in an
/// expression, as `Outer` does.
extension ReferenceSiteTests {
    @Test("""
        a chain's middle part qualifies the next, in a type and in an expression, specialized or not; the \
        chain's last part, and a middle part followed by a static property or ending the chain, don't
        """)
    func chainQualifiers() throws {
        let source = """
            struct Holder {
                let one: Outer.Middle.Inner
                let two: Box<Int>.Middle.Inner
                let three: Outer.Middle
            }
            let four = Outer.Middle.Inner()
            let five = Outer.Middle.Inner.self
            let six = Outer.Middle<Int>.Inner()
            let seven = Outer.Middle.shared
            let eight = Box<Int>.Middle.Inner()
            """
        let middles = (3 ... 7).map { ordinal in
            Member(name: "Middle", ordinal: ordinal, usr: "s:Middle", kind: IndexSymbolKind.struct)
        }
        let found = try Self.sites(
            [
                ("Outer", 0), ("Middle", 0), ("Inner", 0), ("Box", 0), ("Middle", 1), ("Inner", 1), ("Outer", 1),
                ("Middle", 2), ("Outer", 2), ("Middle", 3), ("Inner", 2), ("Outer", 3), ("Middle", 4), ("Inner", 3),
                ("Outer", 4), ("Middle", 5), ("Inner", 4), ("Outer", 5), ("Middle", 6), ("Box", 1), ("Middle", 7),
                ("Inner", 5)
            ],
            in: source,
            marked: false,
            members: middles + [
                Member(name: "Inner", ordinal: 2, usr: "s:InnerInit", kind: IndexSymbolKind.constructor),
                Member(name: "Inner", ordinal: 3, usr: "s:Inner", kind: IndexSymbolKind.struct),
                Member(name: "Inner", ordinal: 4, usr: "s:InnerInit", kind: IndexSymbolKind.constructor),
                Member(name: "shared", ordinal: 0, usr: "s:shared", kind: IndexSymbolKind.staticProperty),
                Member(name: "Inner", ordinal: 5, usr: "s:InnerInit", kind: IndexSymbolKind.constructor)
            ]
        )
        #expect(found == [
            .qualifier, .qualifier, .plain, .qualifier, .qualifier, .plain, .qualifier,
            .plain, .qualifier, .qualifier, .plain, .qualifier, .qualifier, .plain,
            .qualifier, .qualifier, .plain, .qualifier, .plain, .qualifier, .qualifier,
            .plain
        ])
    }
}
