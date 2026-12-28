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
        // In a private class the name has no hash of its own.
        let hidden = ["5coins", "6_coins"].map { "s:3Lib4Till\(hashes[0])C\($0)SivW" }
        #expect(changed(didSet, hidden[0], hidden[1]) == false)
        #expect(changed(didSet, hidden[1], hidden[0]) == false)
        // A property of another type is another, with a macro or named so by hand.
        #expect(changed(didSet, twins[0], twins[1].replacing("Siv", with: "Sdv")))
        for name in ["6_notes", "11item1_notes"] {
            let usrs = ["Si", "Sd"].map { "s:3Lib4TillC\(name)\(hashes[0])\($0)vw" }
            #expect(changed(willSet, usrs[0], usrs[1]))
        }
        #expect(changed(willSet, "s:3Lib4TillC5notes\(hashes[0])Sivw", "s:3Lib4TillC6_notes\(hashes[0])Sivw") == false)
    }

    @Test("a function in an observer is no usr changed fact either when the observer's file or macro changes its USR")
    func functionsInMovedObservers() {
        let source = """
            final class Till {
                var coins = 0 {
                    didSet {
                        func tell() {}
                        tell()
                    }
                }
            }
            """
        let observer = "Lib::Till::var coins { didSet }"
        let key = observer + " / func tell()"
        let hash = "33_" + String(repeating: "A", count: 32) + "LL"
        let other = "33_" + String(repeating: "B", count: 32) + "LL"
        let usrs = ["5coins", "6_coins" + hash, "6_coins" + other].map { "s:3Lib4TillC\($0)SivW" }
        // From the observer `before`, and its function's USR after it, to `after`'s.
        func changes(_ before: (String, String), _ after: (String, String)) -> [String] {
            let rows = Self.rows(["Sources/Lib/A.swift": source]).map { ($0, $0) }
            return IndexFacts(
                old: [observer: before.0, key: before.0 + before.1],
                new: [observer: after.0, key: after.0 + after.1]
            )
            .changes(rows).map(\.key)
        }
        let tell = "4tellL0_yyF"
        #expect(changes((usrs[0], tell), (usrs[1], tell)).isEmpty)
        #expect(changes((usrs[2], tell), (usrs[0], tell)).isEmpty)
        #expect(changes((usrs[1], tell), (usrs[2], tell)).isEmpty)
        #expect(changes((usrs[1], tell), (usrs[1], "4tellL0_yySiF")) == [key])
        // A private type in the function's own USR is no macro's doing.
        #expect(changes((usrs[0], "4tellL0_yySiF"), (usrs[0], "4tellL0_yyAA4Note\(hash)VF")) == [key])
        #expect(changes((usrs[0], "4tellL0_yyAA4Note\(hash)VF"), (usrs[0], "4tellL0_yyAA4Note\(other)VF")) == [key])
        // Nor is one in the type of a local variable, whose name is a function's second.
        let local = ["AA4Note\(hash)V", "AA4NoteV"].map { "s:3Lib3runyyF5coinsL0_\($0)vW" }
        #expect(changes((local[0], tell), (local[1], tell)) == [key])
    }
}
