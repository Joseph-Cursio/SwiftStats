//
//  USRMatchingTests+Moved.swift
//  SwiftStatsCoreTests
//
//  The `usr changed` facts of the observers a macro such as `@Observable`
//  moved, whose USRs are those of a private property of the macro's.
//

@testable import SwiftStatsCore
import Testing

extension USRMatchingTests {
    @Test("""
        an observer a macro moved is no usr changed fact when its file's name or the macro changes its USR; one whose \
        USR changes otherwise is, and so is another record with such a USR
        """)
    func movedObservers() {
        let files = [
            "Sources/Lib/A.swift": """
            final class Till {
                var coins = 0 { didSet { count() } }
                private var notes = 0 { willSet { count() } }
                func count() {}
            }
            """
        ]
        let didSet = "Lib::Till::var coins { didSet }"
        let willSet = "Lib::Till::var notes { willSet } @ Sources/Lib/A.swift"
        let count = "Lib::Till::func count()"
        let hashes = ["A", "B"].map { "33_" + String(repeating: $0, count: 32) + "LL" }
        let twins = hashes.map { "s:3Lib4TillC6_coins\($0)SivW" }
        func changed(_ key: String, _ before: String, _ after: String) -> Bool {
            let rows = Self.rows(files).map { ($0, $0) }
            return IndexFacts(old: [key: before], new: [key: after]).changes(rows).map(\.key) == [key]
        }
        #expect(changed(didSet, twins[0], twins[1]) == false)
        #expect(changed(didSet, "s:3Lib4TillC5coinsSivW", twins[0]) == false)
        #expect(changed(didSet, twins[0], "s:3Lib4TillC5coinsSivW") == false)
        // The word `Till` of a name is written as `B`, its place among the words before.
        #expect(changed(didSet, "s:3Lib4TillC01_B0\(hashes[0])SivW", "s:3Lib4TillC01_B0\(hashes[1])SivW") == false)
        #expect(changed(didSet, "s:3Lib4TillC5coinsSivW", "s:3Lib4TillC5coinsSdvW"))
        #expect(changed(willSet, "s:3Lib4TillC5notes\(hashes[0])Sivw", "s:3Lib4TillC5notes\(hashes[0])Sdvw"))
        #expect(changed(count, twins[0], twins[1]))
        // A property of another type is another, with a macro or named so by hand.
        #expect(changed(didSet, twins[0], twins[1].replacing("Siv", with: "Sdv")))
        for name in ["6_notes", "11item1_notes"] {
            let usrs = ["Si", "Sd"].map { "s:3Lib4TillC\(name)\(hashes[0])\($0)vw" }
            #expect(changed(willSet, usrs[0], usrs[1]))
        }
        #expect(changed(willSet, "s:3Lib4TillC5notes\(hashes[0])Sivw", "s:3Lib4TillC6_notes\(hashes[0])Sivw") == false)
    }
}
