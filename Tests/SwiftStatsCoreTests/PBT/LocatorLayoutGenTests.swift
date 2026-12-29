import Foundation
import PropertyBased
import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// What the generator of table layouts draws (M7b PBT round 2):
/// from a fixed seed, a thousand layouts reach each class
/// `PlatformTableLocatorPBT` requires an exact number of times, and what is
/// written at each place decodes as a table only where the layout says it
/// is good. The counts hold under this engine's generator code.
@Suite("Table layout generator")
struct LocatorLayoutGenTests {
    /// The draws the census makes.
    static let draws = 1_000
    /// The attempts allowed a draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// How many of the thousand layouts reach each class.
    static let census: [String: Int] = [
        LocatorLayoutGen.noTable: 386,
        LocatorLayoutGen.nothingThere: 88,
        LocatorLayoutGen.twoBad: 141,
        LocatorLayoutGen.badBefore: 211,
        LocatorLayoutGen.laterDirectory: 208,
        LocatorLayoutGen.flatRead: 266,
        LocatorLayoutGen.bothGood: 72,
        LocatorLayoutGen.laterGood: 189
    ]

    @Test("a thousand layouts from the census seed reach each class an exact number of times")
    func classes() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let layout = try LocatorLayoutGen.drawn.run(using: &random, limit: Self.attempts)
            for label in LocatorLayoutGen.labels(of: layout) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
        #expect(Set(counts.keys) == Set(LocatorLayoutGen.labels))
    }

    @Test(
        "at every place each kind of holding is written as it says, and only a good table decodes",
        arguments: LocatorLayoutGen.Place.allCases
    )
    func writing(_ place: LocatorLayoutGen.Place) throws {
        let root = try SnapshotHarness.temporaryDirectory("LocatorLayout")
        defer { try? FileManager.default.removeItem(at: root) }
        let count = LocatorLayoutGen.directoryCount.upperBound
        let layout = LocatorLayoutGen.Layout(directories: Array(repeating: [place, place], count: count))
        let directories = try layout.write(under: root)

        #expect(directories.count == count)
        for index in layout.places.indices {
            let file = directories[index / LocatorLayoutGen.files.count]
                .appendingPathComponent(LocatorLayoutGen.files[index % LocatorLayoutGen.files.count])
            var isDirectory: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory)
            let table = (try? Data(contentsOf: file)).flatMap { data in
                try? JSONDecoder().decode(PlatformTable.self, from: data)
            }

            #expect(exists == (place != .absent))
            #expect(isDirectory.boolValue == (place == .folder))
            #expect(table == (place == .good ? LocatorLayoutGen.table(at: index) : nil))
        }
    }
}
