//
//  ProbeTarget.swift
//  coupling-probe
//
//  One target as the probe analyses it: every target with Swift sources is
//  analysed (production, test, executable, macro and plugin), with its
//  Swift files sorted by NFC bytes (design §10.2, C14).
//

/// A target and its files, in the probe's order.
struct ProbeTarget {
    /// The target's name.
    let name: String
    /// The module name SwiftCodeMetrics is given (design §1.2: C99 names in).
    let module: String
    /// Whether `module` came from the fallback rather than describe.
    let computedModuleName: Bool
    /// describe's `type`.
    let type: String
    /// Whether the target is a test target.
    let isTest: Bool
    /// describe's `sources` for the target, as listed.
    let describedSources: [String]
    /// The Swift files, relative to the package root, in NFC, sorted by NFC bytes.
    let files: [String]

    /// The target `described` gives, or nil when it has no Swift source.
    init?(_ described: DescribedTarget) {
        let swiftSources = described.sources.filter { $0.hasSuffix(".swift") }
        guard swiftSources.isEmpty == false else {
            return nil
        }
        name = described.name
        module = described.c99name ?? C99Name.of(described.name)
        computedModuleName = described.c99name == nil
        type = described.type
        isTest = described.type == "test"
        describedSources = described.sources
        files = swiftSources
            .map { NFCOrder.nfc(RelativePath.join(described.path, $0)) }
            .sorted(by: NFCOrder.precedes)
    }
}
