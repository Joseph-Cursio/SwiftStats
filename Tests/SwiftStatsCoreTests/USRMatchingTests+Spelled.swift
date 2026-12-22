//
//  USRMatchingTests+Spelled.swift
//  SwiftStatsCoreTests
//
//  The `usr` match rule on Objective-C USRs that `String`'s `==` reads as
//  equal though their bytes differ (issue 71).
//

@testable import SwiftStatsCore
import Testing

extension USRMatchingTests {
    @Test("""
        two methods whose USRs differ only in Unicode form match each by its own USR, and a record whose USR \
        changes its form alone is a changed USR
        """)
    func spelledUSRs() {
        let old = ["Sources/Lib/A.swift": "func one(_: Int) { print(1) }\nfunc two(_: Int) { print(2, 2) }\n"]
        let new = ["Sources/Lib/A.swift": "func uno(_: Int) { print(3, 3, 3) }\nfunc dos(_: Int) {}\n"]
        let usrs = [SpelledFacts.composed, SpelledFacts.decomposed].map { "c:@M@Lib@objc(cs)\($0)(im)same" }
        let facts = IndexFacts(
            old: ["Lib::func one(_: Int)": usrs[0], "Lib::func two(_: Int)": usrs[1]],
            new: ["Lib::func uno(_: Int)": usrs[0], "Lib::func dos(_: Int)": usrs[1]]
        )

        #expect(usrs[0] == usrs[1])
        let result = FamilyMatcher.match(
            old: FunctionFamily.families(Self.rows(old)),
            new: FunctionFamily.families(Self.rows(new)),
            usrs: facts
        )
        #expect(result.matches.allSatisfy { $0.method == .usr })
        #expect(Set(result.matches.map { "\($0.old.id) \($0.new.id)" }) == [
            "Lib::func one(_: Int) Lib::func uno(_: Int)", "Lib::func two(_: Int) Lib::func dos(_: Int)"
        ])
        let key = "Lib::func one(_: Int)"
        let changes = IndexFacts(old: [key: usrs[0]], new: [key: usrs[1]]).changes(Self.rows(old).map { ($0, $0) })
        #expect(changes.map(\.key) == [key])
    }
}
