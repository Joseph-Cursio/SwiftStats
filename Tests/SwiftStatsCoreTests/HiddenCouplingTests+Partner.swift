//
//  HiddenCouplingTests+Partner.swift
//  SwiftStatsCoreTests
//
//  The line hidden coupling gives for a pair's partner, on
//  `CouplingSignalHarness`' small package (issue 183): there is none when
//  the snapshot has the partner in another file, where it would be wrong.
//

@testable import SwiftStatsCore
import Testing

/// The partner's line.
extension HiddenCouplingTests {
    @Test("a partner the snapshot has in another file than the pair names has no line")
    func movedPartner() throws {
        let made = try TemporaryStore("HiddenCoupling")
        defer { made.remove() }
        let plain = try Harness.plain(in: made.store)
        let pair = try Harness.pair("loneOne", "loneTwo", support: 3, changes: (3, 3), in: plain)
        let loneTwo = try #require(plain.functions.first { $0.name == "loneTwo" })
        var facts = Harness.Facts()
        facts.pairs = ["Sources/Lib/Old.swift", pair.fileB].map { fileB in
            CouplingPair(
                familyA: pair.familyA,
                fileA: pair.fileA,
                familyB: pair.familyB,
                fileB: fileB,
                support: 3,
                changesA: 3,
                changesB: 3
            )
        }
        let signal = try Harness.signal(try Harness.stored(facts, in: made.store), thresholds: SignalThresholds())
        let lines = Dictionary(uniqueKeysWithValues: signal.items.map { ($0.coupling?.partnerFile, $0) })

        #expect(signal.items.count == 2)
        #expect(lines["Sources/Lib/Old.swift"]?.coupling?.partnerLine == nil)
        #expect(lines[pair.fileB]?.coupling?.partnerLine == loneTwo.startLine)
    }
}
