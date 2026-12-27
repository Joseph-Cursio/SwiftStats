@testable import SwiftStatsCore
import Testing

/// Which attached coverage is generated code's (issue 65): the pool of risky
/// + untested leaves out the types whose coverage is all attached in
/// generated files.
@Suite("Coverage attachments")
struct CoverageAttachmentsTests {
    /// Whether each attachment of a type with a region in each of `files`, of
    /// which `G.swift` is generated, is generated. No file has a line of the
    /// type's own, as when it shares its line with a function.
    private static func generated(_ files: [String]) -> [Bool] {
        var attachments = CoverageAttachments(generated: ["G.swift"], parsed: [:], counts: EntryCounts())
        for file in files {
            attachments.attach(
                [RegionFixture.region(1..<9, 1)],
                of: CoverageExportFunction(name: "$s3Kit3OneC5valueSivpfi", count: 1, filenames: [file], regions: []),
                in: file,
                to: .type,
                owner: "Kit::One"
            )
        }
        let placement = PositionPlacement(
            records: [],
            types: [],
            topLevelLines: [:],
            fileScopedTypes: [:],
            roles: .production
        )
        return attachments.attachments(fileLines: [:], kept: [], placement: placement).map(\.generated)
    }

    @Test("a type's attached regions are generated only when every file holding one is, whatever lines it has")
    func generated() {
        #expect(Self.generated(["A.swift"]) == [false])
        #expect(Self.generated(["G.swift"]) == [true])
        #expect(Self.generated(["A.swift", "G.swift"]) == [false])
    }
}
