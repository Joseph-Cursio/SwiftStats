//
//  TypeReferenceAttributionTests+Order.swift
//  SwiftStatsCoreTests
//
//  An edge's first position against the order the walk credits its
//  references in (M7b, design §2.4; step 9's calibration): body and
//  signature references are credited file by file before declaration
//  references, so the first credited reference isn't always the first by
//  file, then offset. Each case puts the earliest reference where the
//  walk reaches it late, and the last puts the first file's references at
//  larger offsets than the second file's, so an order by offset alone
//  picks the wrong file.
//

@testable import SwiftStatsCore
import Testing

extension TypeReferenceAttributionTests {
    @Test("a stored property's type above a method's use of it is the edge's position, though credited after")
    func declarationBeforeBody() throws {
        let source = "struct Target {}\n\nstruct Holder {\n    let kept: Target\n\n"
            + "    func make() -> Int {\n        _ = Target()\n        return 0\n    }\n}\n"
        let report = try SyntaxCouplingHarness.single(source).built().report
        let edge = try #require(report.typeEdges.first { edge in
            edge.source.typePath == "Holder" && edge.target.typePath == "Target"
        })

        #expect(edge.references == 2)
        #expect(edge.file == "Sources/Lib/File.swift")
        #expect(edge.line == 4)
    }

    @Test("an edge's position is in the first file by code point order, whichever file the walk credits first")
    func firstFileWins() throws {
        let early = "protocol Marker {}\n\nextension Holder: Marker {\n    func early() {\n"
            + "        _ = Target()\n    }\n}\n"
        // SwiftCodeMetrics gives a declaration reference no file, so B's
        // lines start past A's last offset: no B range holds A's offsets.
        let padding = String(repeating: "// Holder's declaration, after A's extension.\n", count: 3)
        let late = padding + "struct Target {}\n\nstruct Holder {\n    let kept: Target\n\n"
            + "    func late(_ marker: any Marker) {\n        _ = Target()\n    }\n}\n"
        let harness = try SyntaxCouplingHarness.files([
            (name: "A.swift", source: early),
            (name: "B.swift", source: late)
        ])
        let report = harness.built().report
        let target = try #require(report.typeEdges.first { edge in
            edge.source.typePath == "Holder" && edge.target.typePath == "Target"
        })
        let marker = try #require(report.typeEdges.first { edge in
            edge.source.typePath == "Holder" && edge.target.typePath == "Marker"
        })

        #expect(target.references == 3)
        #expect([target.file, marker.file] == ["Sources/Lib/A.swift", "Sources/Lib/A.swift"])
        #expect([target.line, marker.line] == [5, 3])
        #expect(marker.references == 2)
    }

    @Test("an edge's position is in the first file by code point order, though a later file's offset is smaller")
    func firstFileOverSmallerOffset() throws {
        // A is padded, so its references sit past B's last offset: by
        // offset alone B's would come first, and no range of A holds B's
        // declaration reference.
        let padding = String(repeating: "// Holder's extension, after B's declaration.\n", count: 4)
        let early = padding + "protocol Marker {}\n\nextension Holder: Marker {\n    func early() {\n"
            + "        _ = Target()\n    }\n}\n"
        let late = "struct Target {}\n\nstruct Holder {\n    let kept: Target\n\n"
            + "    func late(_ marker: any Marker) {\n        _ = Target()\n    }\n}\n"
        let harness = try SyntaxCouplingHarness.files([
            (name: "A.swift", source: early),
            (name: "B.swift", source: late)
        ])
        let report = harness.built().report
        let target = try #require(report.typeEdges.first { edge in
            edge.source.typePath == "Holder" && edge.target.typePath == "Target"
        })
        let marker = try #require(report.typeEdges.first { edge in
            edge.source.typePath == "Holder" && edge.target.typePath == "Marker"
        })

        #expect(late.utf8.count < padding.utf8.count)
        #expect([target.references, marker.references] == [3, 2])
        #expect([target.file, marker.file] == ["Sources/Lib/A.swift", "Sources/Lib/A.swift"])
        #expect([target.line, marker.line] == [9, 7])
    }
}
