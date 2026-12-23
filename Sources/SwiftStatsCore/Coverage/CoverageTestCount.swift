//
//  CoverageTestCount.swift
//  SwiftStatsCore
//
//  How many tests are linked to one public function (M5): all of them, and
//  those that refer to it themselves, which only the index tells
//  (`CoverageIndexLinks`).
//

/// The tests linked to a public function.
struct CoverageTestCount: Equatable {
    /// Every linked test.
    let all: Int
    /// Those that refer to it themselves, not only through a helper or a
    /// fixture; nil when the tests were linked by names.
    let direct: Int?
}
