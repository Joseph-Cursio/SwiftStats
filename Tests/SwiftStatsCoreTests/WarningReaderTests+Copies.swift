//
//  WarningReaderTests+Copies.swift
//  SwiftStatsCoreTests
//
//  Which of the build's warnings are copies of one another: those with one
//  place, one ID and one message, not those that only share the place and
//  the ID (issue 124), and that hold when two targets share a file through
//  symbolic links (issue 143).
//

@testable import SwiftStatsCore
import Testing

extension WarningReaderTests {
    /// A package whose targets `Shop` and `Till` each have a link
    /// `Shared` to the folder `Common`, which holds `Price.swift`.
    private static func sharing() throws -> LinkedPackage {
        try LinkedPackage(
            files: ["Common/Price.swift": "func price() { let unused = 1 }\n"],
            links: ["Sources/Shop/Shared": "../../Common", "Sources/Till/Shared": "../../Common"],
            targets: ["Shop", "Till"].map { name in
                DescribedTarget(
                    name: name,
                    type: "library",
                    moduleType: "SwiftTarget",
                    path: "Sources/" + name,
                    sources: ["Shared/Price.swift"]
                )
            }
        )
    }

    /// The findings of `diagnostics` in `package`, as `<file>:<line>:<column>
    /// <rule>: <message>`, and how many warnings were unmapped.
    private static func read(
        _ diagnostics: [BuildDiagnostic],
        in package: LinkedPackage,
        changedFiles: Set<String> = []
    ) -> (findings: [String], unmapped: Int) {
        let read = WarningReader(
            measured: package.measured,
            targets: package.targets,
            root: package.root,
            build: package.build,
            changedFiles: changedFiles
        ).read(diagnostics)
        let findings = read.findings.map { finding in
            let place = finding.places.first
            let position = "\(place?.line ?? 0):\(place?.column ?? 0)"
            return "\(place?.file ?? ""):\(position) \(finding.rule): \(finding.message)"
        }
        return (findings, read.unmapped)
    }

    /// The paths of `Common/Price.swift` through the targets' links.
    private static func links(in package: LinkedPackage) -> [String] {
        ["Shop", "Till"].map { package.root + "/Sources/\($0)/Shared/Price.swift" }
    }

    @Test("a file two targets share through symbolic links has each warning once, and one target's own (issue 143)")
    func sharedFile() throws {
        let package = try Self.sharing()
        defer { package.remove() }
        let links = Self.links(in: package)
        let shared = links.map { Self.warning($0, line: 1, column: 20, identifier: "pbd_never_used") }
        let own = [
            Self.warning(links[0], line: 1, column: 20, identifier: "pbd_never_used", message: "only in Shop"),
            Self.warning(links[1], line: 1, column: 20, identifier: "only_in_till"),
            Self.warning(links[1], line: 1, column: 6, identifier: "pbd_never_used")
        ]
        let file = "Sources/Shop/Shared/Price.swift"
        let expected = [
            "\(file):1:6 pbd_never_used: a warning", "\(file):1:20 only_in_till: a warning",
            "\(file):1:20 pbd_never_used: a warning", "\(file):1:20 pbd_never_used: only in Shop"
        ]
        #expect(Self.read(shared + own, in: package).findings == expected)
        #expect(Self.read(own + shared.reversed(), in: package).findings == expected)
        let changed = Self.read(shared, in: package, changedFiles: [file])
        #expect(changed.findings.isEmpty)
        #expect(changed.unmapped == 1)
    }

    @Test("a file two targets share through symbolic links has the type-check times of both compiles, added up")
    func sharedFileTimings() throws {
        let package = try Self.sharing()
        defer { package.remove() }
        let mapper = TimingMapper(
            measured: package.measured,
            root: package.root,
            build: package.build,
            changedFiles: []
        )
        let mapped = mapper.map(Self.links(in: package).map { link in
            TimingEntry(
                kind: .function,
                hundredths: 100,
                place: BuildPlace(path: link, line: 1, column: 6),
                declaration: nil
            )
        })
        #expect(mapped.records.map(\.milliseconds) == [2])
    }

    @Test("a local package's file shared through links has each warning once, at the first link (issue 143)")
    func sharedFileOfLocalPackage() throws {
        let package = try LinkedPackage(
            files: ["Inner/Common/Price.swift": "func price() { let unused = 1 }\n"],
            links: ["Inner/Sources/Shop": "../Common", "Inner/Sources/Till": "../Common"],
            targets: []
        )
        defer { package.remove() }
        let warnings = ["Till", "Shop"].map { name in
            Self.warning(
                package.root + "/Inner/Sources/\(name)/Price.swift",
                line: 1,
                column: 20,
                identifier: "pbd_never_used"
            )
        }
        let expected = ["Inner/Sources/Shop/Price.swift:1:20 pbd_never_used: a warning"]
        #expect(Self.read(warnings, in: package).findings == expected)
        #expect(Self.read(warnings.reversed(), in: package).findings == expected)
    }

    @Test("copies of one warning at one place, with one ID and one message, collapse")
    func duplicates() throws {
        let plugged = try Self.plugged()
        defer { plugged.package.remove() }
        let file = plugged.root + "/Sources/Lib/Lib.swift"
        let read = plugged.reader(changedFiles: []).read([
            Self.warning(file, line: 2, column: 9, identifier: "pbd_never_used"),
            Self.warning(file, line: 2, column: 9, identifier: "pbd_never_used"),
            Self.warning(file, line: 2, column: 9, identifier: "other_id"),
            Self.warning(file, line: 2, column: 9, identifier: nil, message: "plain"),
            Self.warning(file, line: 2, column: 9, identifier: nil, message: "plain")
        ])
        #expect(read.findings.map(\.rule) == ["other_id", "pbd_never_used", "unidentified"])
    }

    @Test("warnings at one place with one ID and different messages are each a finding, by message (issue 124)")
    func differentMessages() throws {
        let plugged = try Self.plugged()
        defer { plugged.package.remove() }
        let file = plugged.root + "/Sources/Lib/Lib.swift"
        let messages = ["'Old' is deprecated: old type", "'init()' is deprecated: old init"]
        let read = plugged.reader(changedFiles: []).read((messages.reversed() + messages).map { message in
            Self.warning(file, line: 2, column: 9, identifier: "availability_deprecated", message: message)
        })
        #expect(read.findings.map(\.message) == messages)
        #expect(read.findings.allSatisfy { $0.rule == "availability_deprecated" })
        #expect(Self.identities(read.findings).count == 1)
    }

    @Test("a macro's warnings that share their origin and ID are each a finding, once per message (issue 124)")
    func macroMessages() throws {
        let plugged = try Self.plugged()
        defer { plugged.package.remove() }
        let origin = BuildPlace(path: plugged.root + "/Sources/Lib/Lib.swift", line: 2, column: 19)
        let read = plugged.reader(changedFiles: []).read([(1, "one"), (2, "two"), (3, "one")].map { line, message in
            BuildDiagnostic(
                severity: .warning,
                location: .macro(name: "#expect", line: line, column: 9),
                message: message,
                identifier: "bridged_warning",
                group: nil,
                origin: origin
            )
        })
        #expect(read.findings.map(\.message) == ["one", "two"])
        #expect(read.unmapped == 0)
    }
}
