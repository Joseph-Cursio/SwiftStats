import Foundation
@testable import SwiftStatsCore
import Testing

/// An example of P11.1 past design D9's two or three, moved out of
/// `ConfigurationPBT` so it keeps running outside the property suites: a
/// file starting with a byte order mark, read through `load`, which drops
/// the mark before parsing. It calls P11.1's shared check.
@Suite("Configuration: more examples")
struct ConfigurationExampleTests {
    @Test("a file starting with a byte order mark loads: the mark is dropped as the file is read, before parse")
    func byteOrderMarkDropped() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftStatsConfigPBT-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent(SwiftStatsConfiguration.fileName)
        try Data([0xEF, 0xBB, 0xBF] + Array("store: a.sqlite\nexcluded: [x]\n".utf8)).write(to: file)
        let read = ConfigurationPBT.Read { try SwiftStatsConfiguration.load(file, root: directory) }

        #expect(ConfigurationPBT.checkTotal(isValid: true, read: read))
        #expect(try read.get().excluded == ["x"])
    }
}
