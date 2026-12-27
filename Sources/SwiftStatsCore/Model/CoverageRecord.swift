//
//  CoverageRecord.swift
//  SwiftStatsCore
//
//  One production function record's coverage (M5, PRD §7.8): its lines
//  and regions, which test targets ran it, whether a program the tests
//  started did, and for a public function the
//  link kind and how many tests are linked to it. Null, never 0, for
//  what coverage can't say: a record no test bundle has code for carries a
//  reason instead, and a subscript whose accessors carry the coverage has
//  neither data nor a reason.
//

/// A production record's coverage.
public struct CoverageRecord: Codable, Hashable, Sendable {
    /// The record's key.
    public let key: String
    /// Its lines, by llvm-cov's per-function line rule over its own
    /// regions (closures folded in), less the lines of records nested in
    /// it on which none of its regions starts; nil without data.
    public let lines: CoverageTally?
    /// Its code regions, closures folded in, deduplicated by range with
    /// the largest count; nil without data.
    public let regions: CoverageTally?
    /// The test targets whose own test processes ran one of its entries,
    /// sorted; empty without data.
    public let testTargets: [String]
    /// Why it has no data: `no coverage data` (no test bundle holds code
    /// for it: an inactive `#if`, code no test links) or
    /// `not linked into any test bundle` (its module's files are all
    /// missing from the export); nil when it has data, and for a subscript
    /// container.
    public let reason: String?
    /// For a public function (a production, non-generated `public` or
    /// `open` function, initialiser or accessor, or a subscript that is
    /// no container), what kind of function its tests are linked to, which
    /// is the rule when they are linked by names; nil for any other record.
    public let link: CoverageLink?
    /// The tests linked to a public function: those whose target ran it
    /// (`testTargets`) and that refer to it by the coverage build's index,
    /// themselves or through helpers and fixtures, or name it by its `link`
    /// rule when the index wasn't read or has no symbol for it; nil without
    /// data, for a witness, and for any other record.
    public let linkedTests: Int?
    /// Of those, the tests that refer to it themselves, not only through a
    /// helper or a fixture; nil where `linkedTests` is, and where the tests
    /// were linked by names.
    public let directTests: Int?
    /// `ran` when a program the tests started, or a dynamic library they
    /// loaded, ran one of its entries, by the profile it wrote. That counts
    /// in none of the figures above, since the profile names neither the
    /// test nor the build it is from. Nil when none is known to have run
    /// it, and in coverage collected before issue 182.
    public let inStartedPrograms: CoverageProgramRun?

    /// Creates a record's coverage. Fields are documented on their properties.
    public init(
        key: String,
        lines: CoverageTally?,
        regions: CoverageTally?,
        testTargets: [String],
        reason: String?,
        link: CoverageLink?,
        linkedTests: Int?,
        directTests: Int? = nil,
        inStartedPrograms: CoverageProgramRun? = nil
    ) {
        self.key = key
        self.lines = lines
        self.regions = regions
        self.testTargets = testTargets
        self.reason = reason
        self.link = link
        self.linkedTests = linkedTests
        self.directTests = directTests
        self.inStartedPrograms = inStartedPrograms
    }
}
