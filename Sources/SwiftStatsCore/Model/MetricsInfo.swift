//
//  MetricsInfo.swift
//  SwiftStatsCore
//
//  Which SwiftCodeMetrics release and definitions scored a scan (PRD §7.3),
//  so a change of definition is never trended as a change of code. The
//  coupling fields (M7b, design §4) are optional: a report stored before
//  M7b has none, and decodes with each read as nil.
//

/// The SwiftCodeMetrics versions behind every complexity score and coupling
/// value in a report.
public struct MetricsInfo: Codable, Hashable, Sendable {
    /// The SwiftCodeMetrics release.
    public let library: String
    /// The complexity definition version, such as `complexity-1`.
    public let complexityDefinition: String
    /// The SwiftLint release the SwiftLint-compatible count was checked against.
    public let swiftLintReference: String
    /// Whether the package's `.swiftlint.yml` sets
    /// `cyclomatic_complexity.ignores_case_statements`, which the
    /// SwiftLint-compatible count honours.
    public let swiftLintIgnoresCaseStatements: Bool
    /// The coupling definition version, such as `coupling-2`; nil in a
    /// report written before M7b, so its presence marks a scan by an M7b
    /// build.
    public let couplingDefinition: String?
    /// The SDK version of the platform table the scan passed to
    /// SwiftCodeMetrics, such as `27.2`, or `missing` when the table wasn't
    /// found beside the binary; nil before M7b.
    public let platformTable: String?
    /// The swift-syntax release SwiftCodeMetrics was built against, such as
    /// `603.0.2`; nil before M7b.
    public let swiftSyntax: String?

    /// Creates the information. Fields are documented on their properties.
    public init(
        library: String,
        complexityDefinition: String,
        swiftLintReference: String,
        swiftLintIgnoresCaseStatements: Bool,
        couplingDefinition: String?,
        platformTable: String?,
        swiftSyntax: String?
    ) {
        self.library = library
        self.complexityDefinition = complexityDefinition
        self.swiftLintReference = swiftLintReference
        self.swiftLintIgnoresCaseStatements = swiftLintIgnoresCaseStatements
        self.couplingDefinition = couplingDefinition
        self.platformTable = platformTable
        self.swiftSyntax = swiftSyntax
    }
}
