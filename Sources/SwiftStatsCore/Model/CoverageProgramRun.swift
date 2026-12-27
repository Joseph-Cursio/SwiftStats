//
//  CoverageProgramRun.swift
//  SwiftStatsCore
//
//  What the profiles of the programs the tests started, and of the dynamic
//  libraries they loaded, say of a function (PRD §7.8, issue 182). They can
//  show that it ran, never that it didn't: a program that was killed or
//  crashed writes none, and one no test bundle links may have no name in
//  the index to look for. So there is one case, and nil otherwise.
//

/// What the programs the tests started are known to have done with a
/// function.
public enum CoverageProgramRun: String, Codable, CaseIterable, Sendable {
    /// One of them ran it.
    case ran
}
