@testable import SwiftStatsCore
import Testing

/// An example of P9.2 past design D9's two or three, moved out of
/// `PeripheryOutputPBT` so it keeps running outside the property suites:
/// near misses of the nine keys, and a location's line padded with zeros.
/// It calls P9.2's shared check.
@Suite("outskirts output: more examples")
struct PeripheryOutputExampleTests {
    @Test("""
        near misses of the nine keys don't stand in for a missing one, and a location whose line has leading \
        zeros reads as its digits spell it
        """)
    func nearMissesAndPadding() throws {
        let nearMisses = PeripheryEntryDraft(
            notObject: nil,
            fields: PeripheryOutputPBT.draft(["kind": .missing]).fields,
            extras: [
                JSONText.Member(key: "Kind", value: .string("function.free")),
                JSONText.Member(key: "location ", value: .string("a:1:1"))
            ],
            ordinal: Int.max,
            run: .production
        )
        let zeros = LocationDraft(path: "a:b", line: 7, column: 3, flaw: .padded(zeros: 2, inColumn: false))
        let paddedDraft = PeripheryOutputPBT.draft(["location": .location(zeros)])

        for draft in [nearMisses, paddedDraft] {
            let element = try #require(PeripheryEntryDraft.element(of: draft.data))
            let read = PeripheryOutputPBT.Read {
                try PeripheryOutput.fields(of: element, ordinal: draft.ordinal, run: draft.run)
            }

            #expect(PeripheryOutputPBT.checkFields(draft.expected, read: read))
        }
        #expect(nearMisses.expected
            == .refused("JSON lacks \"kind\" in entry 9223372036854775807 of the production run"))
        #expect(zeros.rendered == "a:b:007:3")
    }
}
