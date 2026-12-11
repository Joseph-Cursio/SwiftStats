//
//  CallReceivers.swift
//  SwiftStatsCore
//
//  A record's call keys by SwiftCodeMetrics' receiver kind (M7b, design
//  §2.1): eight named counts in place of SwiftCodeMetrics' dictionary, so
//  no dictionary order reaches the JSON, and a kind with no call is 0. The
//  JSON spells the kinds as the design names them, `self`, `super` and
//  `type` among them.
//

/// Distinct call keys per receiver kind; a kind with no call is 0.
public struct CallReceivers: Codable, Hashable, Sendable {
    /// JSON names: SwiftCodeMetrics' kinds, `self`, `super` and `type`
    /// among them, spelled out.
    enum CodingKeys: String, CodingKey {
        case chain
        case free
        case implicit
        case implicitMember
        case onSelf = "self"
        case onSuper = "super"
        case type
        case unknown
    }

    /// `self`, or a bare own or inherited member (JSON `self`).
    public let onSelf: Int
    /// `super` (JSON `super`).
    public let onSuper: Int
    /// A type name, or a bare static.
    public let type: Int
    /// A module or platform free function.
    public let free: Int
    /// An unqualified callee no table resolves.
    public let implicit: Int
    /// `.member(…)` with no base.
    public let implicitMember: Int
    /// A call result.
    public let chain: Int
    /// Any other receiver expression.
    public let unknown: Int

    /// The eight counts' sum: every call key.
    public var total: Int {
        onSelf + onSuper + type + free + implicit + implicitMember + chain + unknown
    }

    /// Creates the counts. Fields are documented on their properties.
    public init(
        onSelf: Int,
        onSuper: Int,
        type: Int,
        free: Int,
        implicit: Int,
        implicitMember: Int,
        chain: Int,
        unknown: Int
    ) {
        self.onSelf = onSelf
        self.onSuper = onSuper
        self.type = type
        self.free = free
        self.implicit = implicit
        self.implicitMember = implicitMember
        self.chain = chain
        self.unknown = unknown
    }
}
