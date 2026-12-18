//
//  CrossCheckFactsGen+OwnerRecords.swift
//  SwiftStatsCoreTests
//
//  Where the type records of `CrossCheckFactsGen+Owners`' shapes are (M7b,
//  design §6.3 row 13, erratum E11): `Gust`'s, `Wisp`'s and `Husk`'s each
//  inside an extension's record, `Wisp`'s below the file-scoped `Quill`'s;
//  and on the first line of `Spool.swift` the two `Spool`s', each named by
//  its extension as spelled, with `Reed`'s inside the first.
//

@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The file and line the `Spool`s' records and `Reed`'s are on.
    static let spoolRecords = (file: "Spool.swift", lines: 1...1)
    /// Where a local type's record is inside its extension's.
    static let extendedLines = 2...2
    /// Where that extension's record is.
    static let extensionLines = 1...3
    /// Where `Wisp`'s record is, below `Quill`'s.
    static let wispLines = 6...6
    /// Where that one's extension's record is.
    static let wispExtensionLines = 5...7
    /// Where the records of `ownerTypes` are, by place in the pool.
    static let ownerRecords = [
        gustPlace: (file: "Delta+Core.swift", lines: extendedLines),
        wispPlace: (file: "Quill.swift", lines: wispLines),
        huskPlace: (file: "Scratch+Ext.swift", lines: extendedLines),
        reedPlace: spoolRecords,
        stringSpoolPlace: spoolRecords,
        intSpoolPlace: spoolRecords
    ]
    /// The columns of `String.Spool`'s record.
    static let stringSpoolColumns = 20...80
    /// The columns of `Reed`'s record, inside that one.
    static let reedColumns = 50...70
    /// The columns of `Int.Spool`'s record, right of it.
    static let intSpoolColumns = 100...120

    /// Adds to `facts` the functions around `Reed`, whatever the shape, and
    /// `shape`'s extension; and puts the records of the `Spool`s' line in
    /// their places.
    static func place(_ shape: OwnerShape, in facts: inout CrossCheckFacts) {
        facts.functionTypes[spoolRecord] = CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: respelledSpools.first,
            typeFile: nil
        )
        facts.functionTypes[reedRecord] = CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: nil,
            typeFile: nil,
            parentKey: spoolRecord
        )
        switch shape.form {
        case .foreignExtension:
            facts.typeRecords.append(extensionRecord(of: "Delta", file: "Delta+Core.swift", lines: extensionLines))
        case .scopedExtension:
            facts.typeRecords.append(extensionRecord(of: "Quill", file: "Quill.swift", lines: wispExtensionLines))
        case .localNamesake:
            facts.typeRecords.append(extensionRecord(of: "Scratch", file: "Scratch+Ext.swift", lines: extensionLines))
        case .twoKeys, .twoKeysCompiled:
            facts.typeRecords = facts.typeRecords.map(spoolRecord(_:))
        case nil:
            break
        }
    }

    /// `record` in its place on the `Spool`s' line; as it is when it isn't
    /// one of that line's.
    private static func spoolRecord(_ record: CrossCheckFacts.TypeRecord) -> CrossCheckFacts.TypeRecord {
        switch record.name {
        case pool[stringSpoolPlace].typePath:
            lineRecord(respelledSpools.first, stringSpoolColumns, file: record.file, like: record)
        case pool[intSpoolPlace].typePath:
            lineRecord(respelledSpools.second, intSpoolColumns, file: record.file, like: record)
        case pool[reedPlace].typePath:
            lineRecord(record.name, reedColumns, file: record.file, like: record)
        default:
            record
        }
    }

    /// The record of an extension of `name` in `Core`, over `lines` of
    /// `file`.
    private static func extensionRecord(
        of name: String,
        file: String,
        lines: ClosedRange<Int>
    ) -> CrossCheckFacts.TypeRecord {
        CrossCheckFacts.TypeRecord(
            module: "Core",
            name: name,
            file: file,
            isExtension: true,
            isLocal: false,
            range: SourceSpan(
                start: SourcePosition(line: lines.lowerBound, column: 1),
                end: SourcePosition(line: lines.upperBound, column: CrossCheckSamples.recordEndColumn)
            ),
            hasIfConfig: false
        )
    }
}
