//
//  CoverageMarkerLine.swift
//  SwiftStatsCore
//
//  The crash markers of one rule on a line whose own count doesn't say
//  whether they ran (issue 65).
//

/// What coverage says of the crash markers of one rule on a line.
public struct CoverageMarkerLine: Codable, Hashable, Sendable {
    /// The line SwiftProjectLint reports them on.
    public let line: Int
    /// SwiftProjectLint's rule: `forceUnwrap`, `forceTry` or `forceCast`.
    public let rule: String
    /// How many of them are in code that ran 0 times.
    public let unrun: Int
    /// How many are in code no region counts, such as a default argument.
    public let uncounted: Int
    /// How many may not have run though the region holding them did, since
    /// it counts more code than theirs.
    public let unsure: Int
    /// How many there are.
    public let total: Int

    /// Creates a line. Fields are documented on their properties.
    public init(line: Int, rule: String, unrun: Int, uncounted: Int, unsure: Int, total: Int) {
        self.line = line
        self.rule = rule
        self.unrun = unrun
        self.uncounted = uncounted
        self.unsure = unsure
        self.total = total
    }
}
