//
//  MetricsInfoTests.swift
//  SwiftStatsCoreTests
//
//  The SwiftCodeMetrics versions a scan records (PRD §7.3; M7b, design §4):
//  `metrics` as a report stored before M7b holds it, without the coupling
//  fields, still decodes, each read as nil, and writes back without them;
//  a scan's own metrics name SwiftCodeMetrics' coupling definition and
//  swift-syntax release and the platform table it was given.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Decoding and filling `MetricsInfo`.
@Suite("Metrics info")
struct MetricsInfoTests {
    /// `metrics` as a scan before M7b wrote it.
    private static let preM7b = """
        {"complexityDefinition":"complexity-1","library":"0.3.0","swiftLintIgnoresCaseStatements":true,\
        "swiftLintReference":"0.65.1"}
        """

    /// `value` encoded with sorted keys, as the scan JSON is.
    private static func encoded(_ value: MetricsInfo) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(bytes: try encoder.encode(value), encoding: .utf8) ?? ""
    }

    @Test("metrics stored before M7b decode, the coupling fields nil, and encode back unchanged")
    func decodesWithoutCouplingFields() throws {
        let decoded = try JSONDecoder().decode(MetricsInfo.self, from: Data(Self.preM7b.utf8))

        #expect(decoded == MetricsInfo(
            library: "0.3.0",
            complexityDefinition: "complexity-1",
            swiftLintReference: "0.65.1",
            swiftLintIgnoresCaseStatements: true,
            couplingDefinition: nil,
            platformTable: nil,
            swiftSyntax: nil
        ))
        #expect(try Self.encoded(decoded) == Self.preM7b)
    }

    @Test("a scan's metrics name the coupling definition, the swift-syntax release and the table it was given")
    func filled() throws {
        let metrics = ComplexityScorer.metricsInfo(ignoresCaseStatements: false, platformTable: "27.2")

        #expect(metrics.couplingDefinition == "coupling-2")
        #expect(metrics.swiftSyntax == "603.0.2")
        #expect(metrics.platformTable == "27.2")
        #expect(try JSONDecoder().decode(MetricsInfo.self, from: Data(Self.encoded(metrics).utf8)) == metrics)
    }
}
