//
//  TableLocatorModel.swift
//  SwiftStatsCoreTests
//
//  Which platform table a search over directories reads, and the warning
//  when it reads none: written from the M7b design's words on
//  `PlatformTableSource` and the type signatures. Its author had not read
//  `PlatformTableLocator`, its tests or its history.
//
//  Three things come from elsewhere:
//  - The clause that names the files that couldn't be decoded
//    (`; couldn't decode <file1>, <file2>`) wasn't in the design. Its
//    wording was handed to the author from the program's own comment, so
//    the model can't tell whether that wording is right.
//  - The warning has no file, where the design said `""`: settled before
//    this was written. The design has both as built since 2026-12-28.
//  - What is there and isn't a file with a table, a directory of that name
//    included, counts as a file that couldn't be decoded, and all six keys
//    of a table are required: settled too.
//
//  Questions the words leave open, and how they are read here:
//  - A directory is written in the warning as its plain path: no `file://`,
//    no percent escapes, no slash at its end, and links in it not followed.
//  - A directory given twice is searched twice, and it and its files are
//    named twice.
//  - With no directory at all, nothing stands after `looked in `.
//  - A link that leads nowhere could be something or nothing. `Holding` has
//    no case for it, and a generator shouldn't draw one.
//  Only the search over a directory list is modelled. The words don't say
//  what a single file (`.file`) gives when it can't be decoded.
//

import SwiftCodeMetrics

/// The search for the platform table over a list of directories.
enum TableLocatorModel {
    /// A directory of the list, and what its two table places hold.
    struct Directory {
        /// Its plain path, without a slash at the end.
        let path: String
        /// What the Swift Build layout's place holds.
        let nested: Holding
        /// What the native build system's flat place holds.
        let flat: Holding

        /// The two places, in the order they are tried.
        var places: [(file: String, holding: Holding)] {
            [
                (path + "/SwiftCodeMetrics_SwiftCodeMetrics.bundle/Contents/Resources/PlatformTable.json", nested),
                (path + "/SwiftCodeMetrics_SwiftCodeMetrics.bundle/PlatformTable.json", flat)
            ]
        }
    }

    /// What a table place holds.
    enum Holding {
        /// A directory named as the table is.
        case directory
        /// A table with one or more of its six keys left out.
        case incomplete
        /// Nothing is there.
        case nothing
        /// A file whose bytes are no table at all, or can't be read.
        case otherFile
        /// A file with a whole table.
        case table(PlatformTable)
    }

    /// What the search gives.
    struct Outcome {
        /// The table that was read, or the missing one.
        let table: PlatformTable
        /// The path of the file it was read from; nil for the missing one.
        let file: String?
        /// The warnings' messages: none, or the missing table's one. It
        /// has no file.
        let messages: [String]
    }

    /// The table that stands in when none was read.
    static var missing: PlatformTable {
        PlatformTable(
            sdkVersion: "missing",
            types: [],
            protocols: [],
            freeFunctions: [],
            xcTest: [],
            xcTestFreeFunctions: []
        )
    }

    /// The search over `directories`: the first place, in order, whose file
    /// holds a whole table.
    static func locate(_ directories: [Directory]) -> Outcome {
        var undecoded: [String] = []
        for place in directories.flatMap(\.places) {
            switch place.holding {
            case .directory, .incomplete, .otherFile:
                undecoded.append(place.file)

            case .nothing:
                continue

            case .table(let table):
                return Outcome(table: table, file: place.file, messages: [])
            }
        }
        let message = warning(directories: directories.map(\.path), undecoded: undecoded)
        return Outcome(table: missing, file: nil, messages: [message])
    }

    /// The warning after a search of `directories` that read no table and
    /// couldn't decode the files `undecoded`.
    private static func warning(directories: [String], undecoded: [String]) -> String {
        let looked = "looked in " + directories.joined(separator: ", ")
        let failed = undecoded.isEmpty ? "" : "; couldn't decode " + undecoded.joined(separator: ", ")
        return """
            SwiftCodeMetrics' platform table wasn't found beside swiftstats (\(looked)\(failed)): \
            platform types count as external, and coupling records "platform table: missing", \
            so it doesn't compare with a scan that found the table. \
            Copy SwiftCodeMetrics_SwiftCodeMetrics.bundle from the build's products folder beside the binary.
            """
    }
}
