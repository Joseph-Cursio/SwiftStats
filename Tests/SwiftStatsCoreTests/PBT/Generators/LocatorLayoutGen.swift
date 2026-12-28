//
//  LocatorLayoutGen.swift
//  SwiftStatsCoreTests
//
//  Directories with a platform table at none, one or both of their two
//  places, for the property of `PlatformTableLocator` (M7b PBT round 2).
//  A place holds nothing, a good table, or one of five things that
//  aren't one: a table with a value of the wrong type or a key missing, an
//  empty file, a file that isn't JSON, and a directory of the table's name.
//  Each good table has its own SDK version and type, so which one was read
//  shows. The layout is only a decision; `write(under:)` makes it.
//
//  Assumed bound: no link, no file that can't be read for its permissions
//  and no directory given twice.
//

import Foundation
import PropertyBased
import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// Draws directories and what their table places hold.
enum LocatorLayoutGen {
    /// What a table place holds.
    enum Place: CaseIterable, Sendable {
        /// Nothing.
        case absent
        /// An empty file.
        case empty
        /// A directory named as the table is.
        case folder
        /// A good table.
        case good
        /// A table with one of its six keys missing.
        case missingKey
        /// A file that isn't JSON.
        case notJSON
        /// A table whose SDK version is a number.
        case wrongType
    }

    /// The property's input: for each directory, what its Swift Build place
    /// and its flat place hold.
    struct Layout: Sendable, CustomTestStringConvertible {
        /// Each directory's two places, the Swift Build one first.
        let directories: [[Place]]

        /// Every place, in the order they are tried.
        var places: [Place] {
            directories.flatMap(\.self)
        }

        /// Each directory's two places.
        var testDescription: String {
            let rows = directories.enumerated().map { index, pair in
                "candidate\(index): " + pair.map { "\($0)" }.joined(separator: ", ")
            }
            return rows.joined(separator: "\n")
        }

        /// Makes the directories under `root`, each with its places, and
        /// gives them in order.
        func write(under root: URL) throws -> [URL] {
            let manager = FileManager.default
            return try directories.enumerated().map { index, pair in
                let directory = root.appendingPathComponent("candidate\(index)")
                try manager.createDirectory(at: directory, withIntermediateDirectories: true)
                for (side, held) in pair.enumerated() where held != .absent {
                    let file = directory.appendingPathComponent(LocatorLayoutGen.files[side])
                    try manager.createDirectory(
                        at: file.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    if let text = LocatorLayoutGen.text(of: held, at: index * LocatorLayoutGen.files.count + side) {
                        try Data(text.utf8).write(to: file)
                    } else {
                        try manager.createDirectory(at: file, withIntermediateDirectories: true)
                    }
                }
                return directory
            }
        }
    }

    /// Where the table is under a directory, in the Swift Build layout and
    /// in the flat one (M7b design §1.4).
    static let files = [
        "SwiftCodeMetrics_SwiftCodeMetrics.bundle/Contents/Resources/PlatformTable.json",
        "SwiftCodeMetrics_SwiftCodeMetrics.bundle/PlatformTable.json"
    ]
    /// A table's keys that hold a list.
    static let listKeys = ["types", "protocols", "freeFunctions", "xcTest", "xcTestFreeFunctions"]

    /// The weight of an empty place.
    static let absentWeight = 4.0
    /// The weight of a good table.
    static let goodWeight = 2.0
    /// The weight of anything that isn't a table: half for each of five.
    static let badWeight = 2.5
    /// How many directories are searched.
    static let directoryCount = 1...3

    /// Nothing decodes.
    static let noTable = "nothing decodes"
    /// Nothing decodes and nothing is there.
    static let nothingThere = "nothing decodes and nothing is there"
    /// Nothing decodes and two bad files or more are there, whose order
    /// the warning gives.
    static let twoBad = "nothing decodes and two bad files are there"
    /// A bad file is tried before the table that is read.
    static let badBefore = "a bad file before the table read"
    /// The table read isn't in the first directory.
    static let laterDirectory = "a table read from a later directory"
    /// The table read is at the flat place.
    static let flatRead = "a flat table read"
    /// The directory of the table read has a good one at both places.
    static let bothGood = "a good table at both places"
    /// A directory after the table read has a good one too.
    static let laterGood = "a good table in a directory after the one read"

    /// Every class, for the property and the census.
    static let labels = [
        noTable, nothingThere, twoBad, badBefore, laterDirectory, flatRead, bothGood, laterGood
    ]

    /// A place.
    static let place = Gen.frequency(
        (absentWeight, Gen.always(Place.absent)),
        (goodWeight, Gen.always(Place.good)),
        (badWeight, Pick.element(of: [Place.wrongType, .empty, .notJSON, .missingKey, .folder]))
    )

    /// The input.
    static let drawn = zip(place, place).map { [$0, $1] }.array(of: directoryCount).map(Layout.init)

    /// The table that a good place, the `index`th tried, holds.
    static func table(at index: Int) -> PlatformTable {
        PlatformTable(
            sdkVersion: "place \(index)",
            types: ["Type\(index)"],
            protocols: ["Protocol\(index)"],
            freeFunctions: [],
            xcTest: [],
            xcTestFreeFunctions: []
        )
    }

    /// The text of the file at a place, the `index`th tried, that holds
    /// `place`; nil for what is no file.
    static func text(of place: Place, at index: Int) -> String? {
        let version = "\"sdkVersion\": \"place \(index)\""
        let lists = listKeys.map { key in
            switch key {
            case "types":
                "\"types\": [\"Type\(index)\"]"

            case "protocols":
                "\"protocols\": [\"Protocol\(index)\"]"

            default:
                "\"\(key)\": []"
            }
        }
        switch place {
        case .absent, .folder:
            return nil

        case .empty:
            return ""

        case .good:
            return "{" + ([version] + lists).joined(separator: ", ") + "}"

        case .missingKey:
            // Each place leaves out another of the six keys.
            let pairs = [version] + lists
            let kept = pairs.enumerated().filter { $0.offset != index % pairs.count }.map(\.element)
            return "{" + kept.joined(separator: ", ") + "}"

        case .notJSON:
            return "PlatformTable"

        case .wrongType:
            return "{" + (["\"sdkVersion\": \(index)"] + lists).joined(separator: ", ") + "}"
        }
    }

    /// The classes `layout` is in, read from its decisions.
    static func labels(of layout: Layout) -> [String] {
        let places = layout.places
        guard let read = places.firstIndex(of: .good) else {
            let bad = places.count { $0 != .absent }
            return [(true, noTable), (bad == 0, nothingThere), (bad > 1, twoBad)].filter(\.0).map(\.1)
        }
        let (directory, side) = read.quotientAndRemainder(dividingBy: files.count)
        let classes = [
            (places[..<read].contains { $0 != .absent }, badBefore),
            (directory > 0, laterDirectory),
            (side > 0, flatRead),
            (layout.directories[directory].allSatisfy { $0 == .good }, bothGood),
            (layout.directories[(directory + 1)...].contains { $0.contains(.good) }, laterGood)
        ]
        return classes.filter(\.0).map(\.1)
    }
}
