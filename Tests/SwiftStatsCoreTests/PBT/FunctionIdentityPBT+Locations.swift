//
//  FunctionIdentityPBT+Locations.swift
//  SwiftStatsCoreTests
//
//  P4.7's examples of the longest suffixes and of keys naming their file:
//  four roots in one file whose second round of renames gives the file
//  part and three `:number` groups after it, four location groups, whose
//  matching forms drop them all (P4.7 draws such a case through
//  `RecordGen`'s crowd and requires it; this pins its smallest shape),
//  and a meta-test that feeds P4.7's check a resolution in which a child
//  was renamed before its parent, so its key names the file twice.
//

@testable import SwiftStatsCore
import Testing

/// P4.7: the longest suffixes, and keys naming their file once.
extension FunctionIdentityPBT {
    /// Four `run()` roots in Shelf.swift: one outside a file scope at 1:1,
    /// a private one sharing its line, one outside a file scope on line 2,
    /// and a private one on line 3.
    static let fourRootDrafts = [
        RecordDraft(file: 0, declaration: 0, isFileScoped: false, hash: 0, sharesLine: false, children: []),
        RecordDraft(file: 0, declaration: 0, isFileScoped: true, hash: 0, sharesLine: true, children: []),
        RecordDraft(file: 0, declaration: 0, isFileScoped: false, hash: 0, sharesLine: false, children: []),
        RecordDraft(file: 0, declaration: 0, isFileScoped: true, hash: 0, sharesLine: false, children: [])
    ]

    /// `records` with `segment`, a nested key's own segment after a file
    /// part, given ` @ <file>` before its location in every key and parent
    /// key, as a resolver that renames a child before its parent leaves it.
    static func namingFileTwice(_ records: [FunctionRecord], segment: String, file: String) -> [FunctionRecord] {
        let location = segment.drop { $0 != ":" }
        let twice = segment.dropLast(location.count) + RecordGen.fileMarker + file + location
        return records.map { record in
            record.replacingKeys(
                key: record.key.replacingOccurrences(of: segment, with: twice),
                parentKey: record.parentKey?.replacingOccurrences(of: segment, with: twice)
            )
        }
    }

    @Test("four roots of one file renamed over two rounds get four location groups, and the matching form drops them")
    func fourLocationGroups() {
        let input = RecordCase(drafts: Self.fourRootDrafts)
        let resolved = KeyCollisions.resolve(input.records)
        let forms = resolved.records.map { KeyForm.withoutFile($0.key, file: $0.file) }
        let again = KeyCollisions.resolve(resolved.records)
        let shelf = "Lib::func run() @ Sources/Lib/Shelf.swift"

        #expect(Self.checkCollisions(input, resolved: resolved, forms: forms, again: again))
        #expect(resolved.records.map(\.key) == [shelf + ":1:1:1", shelf + ":1:1:15", shelf + ":2", shelf + ":3"])
        #expect(resolved.warnings.map(\.message) == [
            KeyCollisions.warningLead + "Lib::func run()",
            KeyCollisions.warningLead + shelf,
            KeyCollisions.warningLead + shelf + ":1"
        ])
        #expect(forms == Array(repeating: "Lib::func run()", count: 4))
    }

    @Test("a planted resolution that renames a child before its parent, naming the file twice, fails P4.7's law")
    func fileNamedTwiceDetected() {
        let input = RecordCase(drafts: Self.siblingDrafts)
        let resolved = KeyCollisions.resolve(input.records)
        let file = RecordGen.files[0]
        let planted = Self.namingFileTwice(resolved.records, segment: " / func help():2", file: file)
        let forms = planted.map { KeyForm.withoutFile($0.key, file: $0.file) }

        #expect(planted[2].key == "Lib::func run() @ \(file) / func help() @ \(file):2 / func deep()")
        #expect(forms == resolved.records.map { KeyForm.withoutFile($0.key, file: $0.file) })
        PlantedDefect.expectDetected("a child renamed before its parent", sourceLocation: #_sourceLocation) {
            Self.checkCollisions(input, resolved: (planted, resolved.warnings), forms: forms, again: (planted, []))
        }
    }
}
