//
//  CrossCheckFactsGen+CrowdedRecords.swift
//  SwiftStatsCoreTests
//
//  Where the type records of `CrossCheckFactsGen+Crowding`'s two lines are
//  (M7b, design §6.3 row 13, erratum E11). `Fable`'s line is the first of
//  `Fable.swift`: a record left of `Fable`'s, `Fable`'s with `Mote`'s inside,
//  and a record right of it, each ending on the line, all under one `#if`
//  (`Crowding.types`). The `Collector`s' is the first of `Collector.swift`:
//  when they have a record each, the first one's ends on it and the second
//  one's starts after that and ends where the record they share does,
//  holding `Leaf`'s on the next line.
//

@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// `Fable`'s file and line, which `Mote`'s record is on too.
    static let fableRecord = (file: "Fable.swift", lines: 1...1)
    /// Where the records of `Fable`'s line are, by place in the pool.
    static let crowdedRecords = [fablePlace: fableRecord, motePlace: fableRecord]
    /// The columns of a record left of `Fable`'s.
    static let beforeColumns = 1...10
    /// The columns of `Fable`'s record.
    static let fableColumns = 20...80
    /// The columns of `Mote`'s record, inside `Fable`'s.
    static let moteColumns = 40...60
    /// The columns of `Element`'s record, right of `Fable`'s.
    static let afterColumns = 90...99
    /// The columns of the first `Collector`'s record when each has its own.
    static let collectorColumns = 1...20
    /// The column the second `Collector`'s record then starts at.
    static let secondCollectorColumn = 30

    /// Places the records of both lines among `facts`', as `crowding` says.
    static func place(_ crowding: Crowding, in facts: inout CrossCheckFacts) {
        placeFable(crowding.neighbour, in: &facts)
        if crowding.apart {
            placeCollectors(in: &facts)
        }
    }

    /// Places the records of `Fable`'s line among `facts`', `neighbour`'s
    /// too; nothing stands left of `Fable` when it isn't there.
    private static func placeFable(_ neighbour: Neighbour, in facts: inout CrossCheckFacts) {
        let fable = facts.typeRecords.first { $0.name == pool[fablePlace].typePath }
        facts.typeRecords = facts.typeRecords.map { record in
            switch record.name {
            case pool[fablePlace].typePath:
                lineRecord(record.name, fableColumns, file: fableRecord.file, like: record)
            case pool[motePlace].typePath:
                lineRecord(record.name, moteColumns, file: fableRecord.file, like: record)
            case pool[elementPlace].typePath where neighbour == .respelledAfter:
                lineRecord(respelledElement, afterColumns, file: fableRecord.file, like: record)
            default:
                record
            }
        }
        if neighbour == .respelledAfter {
            facts.syntaxTypes = facts.syntaxTypes.map { type in
                type.identity == pool[elementPlace] ? CrossCheckFacts.SyntaxType(
                    identity: type.identity,
                    isTest: type.isTest,
                    file: fableRecord.file,
                    line: fableRecord.lines.lowerBound
                ) : type
            }
        }
        if let fable, let name = neighbour.nameBefore {
            facts.typeRecords.append(CrossCheckFacts.TypeRecord(
                module: fable.module,
                name: name,
                file: fable.file,
                isExtension: neighbour == .extensionBefore,
                isLocal: neighbour == .localBefore,
                range: lineRange(beforeColumns),
                hasIfConfig: fable.hasIfConfig
            ))
        }
    }

    /// Ends the first `Collector`'s record among `facts`' before the
    /// second's starts, under one `#if`, when both are there.
    private static func placeCollectors(in facts: inout CrossCheckFacts) {
        let found = facts.typeRecords.indices.filter { index in
            facts.typeRecords[index].name == pool[firstCollector].typePath
        }
        guard let first = found.first, let second = found.last, first != second else {
            return
        }
        let shared = facts.typeRecords[second]
        let start = SourcePosition(line: shared.range.start.line, column: secondCollectorColumn)
        for (index, range) in [
            (first, lineRange(collectorColumns)),
            (second, SourceSpan(start: start, end: shared.range.end))
        ] {
            facts.typeRecords[index] = CrossCheckFacts.TypeRecord(
                module: shared.module,
                name: shared.name,
                file: shared.file,
                isExtension: false,
                isLocal: true,
                range: range,
                hasIfConfig: shared.hasIfConfig
            )
        }
    }

    /// `record`, named `name`, at `columns` of `file`'s first line.
    static func lineRecord(
        _ name: String,
        _ columns: ClosedRange<Int>,
        file: String,
        like record: CrossCheckFacts.TypeRecord
    ) -> CrossCheckFacts.TypeRecord {
        CrossCheckFacts.TypeRecord(
            module: record.module,
            name: name,
            file: file,
            isExtension: record.isExtension,
            isLocal: record.isLocal,
            range: lineRange(columns),
            hasIfConfig: record.hasIfConfig
        )
    }

    /// `columns` of a file's first line.
    private static func lineRange(_ columns: ClosedRange<Int>) -> SourceSpan {
        SourceSpan(
            start: SourcePosition(line: 1, column: columns.lowerBound),
            end: SourcePosition(line: 1, column: columns.upperBound)
        )
    }
}
