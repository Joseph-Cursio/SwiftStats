//
//  CoverageKeptTests.swift
//  SwiftStatsCore
//
//  The tests a coverage run ran, as far as the scan can tell: every test
//  of the inventory its `--skip` regexes didn't leave out
//  (`TestSkipFilter`). Only these count for a public function.
//

/// The tests of a scan that a coverage run didn't skip.
enum CoverageKeptTests {
    /// A test and its function record.
    struct Test {
        /// The test.
        let test: TestRecord
        /// The record of its function.
        let record: FunctionRecord
    }

    /// The tests of `measured` that `skipPatterns`, the run's `--skip`
    /// regexes, don't match, in inventory order.
    static func kept(in measured: ScanMeasurements, skipPatterns: [String]) -> [Test] {
        let skip = TestSkipFilter(patterns: skipPatterns)
        let records = Dictionary(measured.records.map { ($0.key, $0) }) { first, _ in first }
        return measured.tests.compactMap { test in
            // Every test record is built from the function record of its key.
            guard let record = records[test.key] else {
                return nil
            }
            let signature = measured.signatures[record.file]?[record.range.start]
            let identity = measured.testIdentities[test.key]
            let suites = measured.testSuites[test.module] ?? []
            if skip.skips(test, record: record, signature: signature, identity: identity, suites: suites) {
                return nil
            }
            return Test(test: test, record: record)
        }
    }
}
