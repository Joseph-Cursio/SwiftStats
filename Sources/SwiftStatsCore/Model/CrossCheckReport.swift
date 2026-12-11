//
//  CrossCheckReport.swift
//  SwiftStatsCore
//
//  The comparison of the syntax and index coupling values (M7b, design
//  §6). Until it is built (design §12, step 7) every scan holds the
//  placeholder: not compared, because the cross-check isn't built yet.
//

/// The cross-check of the syntax side against the index side.
public struct CrossCheckReport: Codable, Hashable, Sendable {
    /// Why the two sides weren't compared.
    public struct NotCompared: Codable, Hashable, Sendable {
        /// The reason, by name.
        public let reason: String
        /// The reason, as printed.
        public let text: String
    }

    /// The placeholder every scan holds until the cross-check is built.
    static let notBuilt = Self(notCompared: NotCompared(reason: "notBuilt", text: "the cross-check is not built yet"))

    /// Why the two sides weren't compared; nil when they were.
    public let notCompared: NotCompared?
}
