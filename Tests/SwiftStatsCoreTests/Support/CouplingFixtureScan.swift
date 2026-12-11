//
//  CouplingFixtureScan.swift
//  SwiftStatsCoreTests
//
//  Scans of the Coupling fixture (M7b, design §9.1 "Harness"): at T0, with
//  no tier asked for, and at T1 over its recorded build and dump, both as
//  `IndexFixtureScan` scans a copy, so nothing is built or read for real;
//  the T1 scan can read the committed fixture platform table.
//

/// Scans of a copy of the Coupling fixture.
enum CouplingFixtureScan {
    /// A scan of the Coupling fixture asking for no tier: the T1 group's
    /// collectors are not requested.
    static func syntaxOnly() throws -> IndexFixtureScan {
        var scan = try IndexFixtureScan(.coupling)
        scan.requestsIndex = false
        return scan
    }

    /// A scan of the Coupling fixture with `--index`, over its recorded
    /// build and dump.
    static func indexed() throws -> IndexFixtureScan {
        try IndexFixtureScan(.coupling)
    }

    /// `indexed()` reading the committed fixture platform table, for a
    /// test whose numbers the bundled table mustn't move (design §1.4).
    static func indexedOnFixtureTable() throws -> IndexFixtureScan {
        var scan = try indexed()
        scan.platformTable = SyntaxWalkHarness.fixtureTable
        return scan
    }
}
